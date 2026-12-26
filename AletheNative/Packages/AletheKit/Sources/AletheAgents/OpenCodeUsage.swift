import Foundation

public enum OpenCodeUsage {
    public struct Output: Sendable {
        public var data: Data
        public var status: Int32

        public init(data: Data, status: Int32) {
            self.data = data
            self.status = status
        }
    }

    public typealias Run = @Sendable (String, [String]) async -> Output?

    struct Meter {
        var window: UsageWindow
        var limited: Bool
    }

    static let limitsPath = "/api/experimental/usage/limits"
    static let arguments = ["api", "GET", limitsPath]
    static let meterLabels = [("rolling", "5h"), ("weekly", "7d"), ("monthly", "month")]

    public static func usage(executable: String?, now: Date = Date(),
                             run: @escaping Run = { await OpenCodeUsage.output($0, $1) }) async -> ProviderUsage {
        guard let executable else { return ProviderUsage(agent: .opencode, status: .noCLI) }
        guard let output = await run(executable, arguments) else {
            return ProviderUsage(agent: .opencode, status: .unavailable("opencode api"))
        }
        guard output.status == 0 else { return ProviderUsage(agent: .opencode, status: .unavailable("opencode 2.x")) }
        return parse(output.data, now: now)
    }

    public static func parse(_ answer: Data, now: Date = Date()) -> ProviderUsage {
        guard let object = (try? JSONSerialization.jsonObject(with: answer)) as? [String: Any],
              let data = object["data"] else { return ProviderUsage(agent: .opencode, status: .unavailable("format")) }
        if data is NSNull { return ProviderUsage(agent: .opencode, status: .noAuth) }
        let body = data as? [String: Any] ?? [:]
        let workspace = (body["workspace"] as? [String: Any])?["name"] as? String
        guard let subscription = body["go"] as? [String: Any] else {
            return ProviderUsage(agent: .opencode, status: .noSubscription, plan: workspace)
        }
        let meters = meterLabels.compactMap { key, label in meter(label, subscription[key] as? [String: Any]) }
        guard !meters.isEmpty else {
            return ProviderUsage(agent: .opencode, status: .unavailable("format"), plan: workspace)
        }
        var usage = ProviderUsage(agent: .opencode, status: .ready, windows: meters.map(\.window), plan: workspace,
                                  rateLimited: meters.contains(where: \.limited))
        usage.fetchedAt = now
        return usage
    }

    static func meter(_ label: String, _ entry: [String: Any]?) -> Meter? {
        guard let entry, let percent = entry["percent"] as? Double, percent.isFinite, percent >= 0 else { return nil }
        let limited = entry["limited"] as? Bool ?? false
        let resetsAt = (entry["resetsAt"] as? Int64).map { Date(timeIntervalSince1970: Double($0) / 1000) }
        return Meter(window: UsageWindow(label: label, usedPercent: limited ? 100 : percent, resetsAt: resetsAt),
                     limited: limited)
    }

    public static func output(_ executable: String, _ arguments: [String]) async -> Output? {
        await Task.detached { run(executable, arguments) }.value
    }

    static func run(_ executable: String, _ arguments: [String]) -> Output? {
        let process = Process()
        process.executableURL = URL(filePath: executable)
        process.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        let folder = URL(filePath: executable).deletingLastPathComponent().path(percentEncoded: false)
        environment["PATH"] = folder + ":" + (environment["PATH"] ?? "/usr/bin:/bin")
        process.environment = environment
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let watchdog = Task.detached {
            try? await Task.sleep(for: .seconds(20))
            if process.isRunning { process.terminate() }
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        watchdog.cancel()
        return Output(data: data, status: process.terminationStatus)
    }
}
