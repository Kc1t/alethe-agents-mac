@testable import AletheAgents
import Foundation
import Testing

private final class OpenCodeRuns: @unchecked Sendable {
    private let lock = NSLock()
    private var seen: [[String]] = []

    var calls: [[String]] { lock.withLock { seen } }

    func record(_ executable: String, _ arguments: [String]) { lock.withLock { seen.append([executable] + arguments) } }
}

@Suite struct OpenCodeUsageTests {
    private func parse(_ json: String) -> ProviderUsage { OpenCodeUsage.parse(Data(json.utf8)) }

    @Test func parsesGoMetersAndResetTimes() {
        let usage = parse(#"""
            {"location":{"directory":"/x"},"data":{"workspace":{"id":"wrk","name":"Personal","usageURL":"https://\#
            example.test"},"budgets":[],"go":{"rolling":{"percent":12.5,"limited":false,"resetsAt":1798311420000},\#
            "weekly":{"percent":100,"limited":true,"resetsAt":1798412400000},"monthly":{"percent":34,"limited":false,\#
            "resetsAt":1798312680000}}}}
            """#)
        #expect(usage.status == .ready)
        #expect(usage.plan == "Personal", "the workspace name")
        #expect(usage.windows.map(\.label) == ["5h", "7d", "month"])
        #expect(usage.windows.map(\.usedPercent) == [12.5, 100, 34])
        #expect(usage.rateLimited)
        #expect(usage.windows[2].resetsAt == Date(timeIntervalSince1970: 1_798_312_680))
    }

    @Test func aLimitedMeterShowsAsFull() {
        let usage = parse(#"{"data":{"go":{"weekly":{"percent":40,"limited":true},"monthly":{"percent":10}}}}"#)
        #expect(usage.windows.map(\.usedPercent) == [100, 10])
        #expect(usage.windows.allSatisfy { $0.resetsAt == nil })
    }

    @Test func noAccountSignInIsNoAuthInsteadOfZero() {
        let usage = parse(#"{"location":{"directory":"/x"},"data":null}"#)
        #expect(usage.status == .noAuth)
        #expect(usage.windows.isEmpty && usage.plan == nil)
    }

    @Test func aWorkspaceWithoutGoHasNoSubscription() {
        let usage = parse(#"{"data":{"workspace":{"id":"w","name":"Zen","usageURL":"u"},"budgets":[]}}"#)
        #expect(usage.status == .noSubscription)
        #expect(usage.plan == "Zen")
    }

    @Test func anAnswerWithoutDataIsUnavailableNotNoAuth() {
        #expect(parse(#"{"error":"x"}"#).status == .unavailable("format"))
        #expect(parse("not json").status == .unavailable("format"))
        #expect(parse(#"{"data":{"go":{}}}"#).status == .unavailable("format"))
    }

    @Test func readsTheLimitsRouteOfTheInstalledCLI() async {
        let runs = OpenCodeRuns()
        let answer = Data(#"{"data":{"go":{"rolling":{"percent":5}}}}"#.utf8)
        let usage = await OpenCodeUsage.usage(executable: "/opt/bin/opencode") { executable, arguments in
            runs.record(executable, arguments)
            return OpenCodeUsage.Output(data: answer, status: 0)
        }
        #expect(usage.status == .ready)
        #expect(runs.calls == [["/opt/bin/opencode", "api", "GET", "/api/experimental/usage/limits"]])
    }

    @Test func withoutTheCLINothingRunsAndAFailingCLIIsUnavailable() async {
        let runs = OpenCodeRuns()
        let missing = await OpenCodeUsage.usage(executable: nil) { executable, arguments in
            runs.record(executable, arguments)
            return nil
        }
        #expect(missing.status == .noCLI)
        #expect(runs.calls.isEmpty)
        let failed = await OpenCodeUsage.usage(executable: "/opt/bin/opencode") { _, _ in
            OpenCodeUsage.Output(data: Data(#"{"data":null}"#.utf8), status: 1)
        }
        #expect(failed.status == .unavailable("opencode 2.x"), "an exit code other than 0 is not read as an answer")
        #expect(await OpenCodeUsage.usage(executable: "/opt/bin/opencode") { _, _ in nil }.status
            == .unavailable("opencode api"))
    }

    @Test func theRunnerKeepsStandardOutputAndTheExitCode() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "alethe-opencode-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = folder.appending(path: "opencode")
        try Data("#!/bin/sh\necho \"$1 $2 $3\"\necho noise >&2\nexit 3\n".utf8).write(to: script)
        let path = script.path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        let output = try #require(await OpenCodeUsage.output(path, OpenCodeUsage.arguments))
        #expect(String(bytes: output.data, encoding: .utf8) == "api GET /api/experimental/usage/limits\n")
        #expect(output.status == 3)
    }
}
