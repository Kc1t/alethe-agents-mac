import AletheIntegrations
import Foundation

public struct CodexModelOption: Hashable, Sendable {
    public var model: String
    public var name: String
    public var defaultEffort: String?
    public var efforts: [String]

    public init(model: String, name: String, defaultEffort: String?, efforts: [String]) {
        self.model = model
        self.name = name
        self.defaultEffort = defaultEffort
        self.efforts = efforts
    }
}

public enum CodexModelListError: Error, Hashable, Sendable {
    case notInstalled
    case didNotStart
    case timedOut
    case exited
    case refused(String)
}

public enum CodexModelList {
    public static let requestID = 2
    public static let commonEfforts = ["low", "medium", "high", "xhigh", "max"]
    public static let replyTimeout: Duration = .seconds(15)
    public static let exitWait: Duration = .seconds(5)

    public static let requests: [OrderedJSON] = [
        [
            "id": 1, "method": "initialize",
            "params": ["clientInfo": ["name": "alethe-orchestrator", "title": "Alethe", "version": "1"]],
        ],
        ["method": "initialized"],
        ["id": .integer(requestID), "method": "model/list", "params": ["limit": 100]],
    ]

    public static func options(from result: OrderedJSON?) -> [CodexModelOption] {
        (result?.objectValue?["data"]?.arrayValue ?? []).compactMap { entry -> CodexModelOption? in
            guard let object = entry.objectValue, object["hidden"]?.boolValue != true,
                  let model = object["model"]?.stringValue else { return nil }
            let efforts = (object["supportedReasoningEfforts"]?.arrayValue ?? []).compactMap {
                $0.objectValue?["reasoningEffort"]?.stringValue
            }
            return CodexModelOption(model: model, name: object["displayName"]?.stringValue ?? model,
                                    defaultEffort: object["defaultReasoningEffort"]?.stringValue, efforts: efforts)
        }
    }

    public static func efforts(for model: String?, in models: [CodexModelOption]) -> [String] {
        guard !models.isEmpty else { return commonEfforts }
        if let match = models.first(where: { $0.model == model }) { return match.efforts }
        var seen = Set<String>()
        return models.flatMap(\.efforts).filter { seen.insert($0).inserted }
    }

    public static func ask(_ launcher: Launcher, environment: [String: String], directory: URL,
                           timeout: Duration = replyTimeout) async throws(CodexModelListError) -> [CodexModelOption] {
        let process: WorkerProcess
        do {
            process = try WorkerProcess.spawn(launcher, in: directory, environment: environment)
        } catch {
            throw CodexModelListError.didNotStart
        }
        let written = await write(requests, to: process)
        var outcome = Outcome.ended
        if written { outcome = await answer(on: process.lines, timeout: timeout) }
        await settle(process)
        guard written else { throw CodexModelListError.didNotStart }
        guard case .reply(let object) = outcome else {
            throw outcome == .ended ? CodexModelListError.exited : CodexModelListError.timedOut
        }
        if let error = object["error"] { throw CodexModelListError.refused(error.compactRendered()) }
        return options(from: object["result"])
    }

    enum Outcome: Hashable, Sendable {
        case reply(OrderedJSONObject)
        case ended
        case timedOut
    }

    static func answer(on lines: AsyncStream<OrderedJSON>, timeout: Duration) async -> Outcome {
        await withTaskGroup(of: Outcome.self) { group in
            group.addTask {
                for await line in lines {
                    if let object = line.objectValue, object["id"]?.intValue == requestID { return .reply(object) }
                }
                return .ended
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return .timedOut
            }
            let first = await group.next() ?? .timedOut
            group.cancelAll()
            return first
        }
    }

    private static func write(_ requests: [OrderedJSON], to process: WorkerProcess) async -> Bool {
        for request in requests {
            do {
                try await process.writer.sendAndWait(request)
            } catch {
                return false
            }
        }
        return true
    }

    private static func settle(_ process: WorkerProcess) async {
        process.writer.close()
        let deadline = ContinuousClock.now.advanced(by: exitWait)
        var running = await process.isRunning
        while running, ContinuousClock.now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
            running = await process.isRunning
        }
        await process.terminate()
    }
}

public actor CodexModelCatalog {
    public static let defaultLifetime: Duration = .seconds(600)

    private let lifetime: Duration
    private var cached: (at: ContinuousClock.Instant, models: [CodexModelOption])?

    public init(lifetime: Duration = CodexModelCatalog.defaultLifetime) {
        self.lifetime = lifetime
    }

    public func models(
        _ ask: @Sendable () async throws(CodexModelListError) -> [CodexModelOption]
    ) async throws(CodexModelListError) -> [CodexModelOption] {
        if let cached, cached.at.duration(to: .now) < lifetime { return cached.models }
        let models = try await ask()
        cached = (.now, models)
        return models
    }
}
