import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Synchronization
import Testing

private final class Collected: Sendable {
    private let updates = Mutex<[JobActivity]>([])

    func add(_ update: JobActivity) { updates.withLock { $0.append(update) } }

    var all: [JobActivity] { updates.withLock { $0 } }
}

private func temporaryDirectory(_ tag: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "alethe-activity-\(tag)-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func makeCore(_ launcher: Launcher) -> OrchestratorCore {
    var launchers = WorkerLaunchers()
    launchers.set(launcher)
    return OrchestratorCore(configuration: .init(launchers: launchers, uncommittedDiff: { _ in nil },
                                                 terminationGrace: .milliseconds(500)))
}

private func streamingCodex(in folder: URL) throws -> Launcher {
    let script = folder.appending(path: "streaming-codex.sh")
    try #"""
    run='{"type":"commandExecution","id":"exec-1","command":"ls -la"'
    while IFS= read -r line; do
      case "$line" in
        *'"method":"thread/start"'*)
          printf '{"id":2,"result":{"thread":{"id":"thread-1"}}}\n' ;;
        *'"method":"turn/start"'*)
          printf '{"method":"turn/started","params":{"turn":{"id":"turn-1"}}}\n'
          printf '{"method":"item/started","params":{"item":%s,"status":"inProgress"}}}\n' "$run"
          printf '{"method":"item/commandExecution/outputDelta","params":{"itemId":"exec-1","delta":"total 0"}}\n'
          printf '{"method":"item/completed","params":{"item":%s,"status":"completed","exitCode":0}}}\n' "$run"
          printf '{"method":"item/completed","params":{"item":{"type":"agentMessage","id":"msg-1","text":"done"}}}\n'
          printf '{"method":"turn/completed","params":{}}\n' ;;
      esac
    done
    """#.write(to: script, atomically: true, encoding: .utf8)
    return Launcher(kind: WorkerAgent.codex, program: URL(filePath: "/bin/sh"), arguments: [script.path])
}

private func delegate(_ core: OrchestratorCore, in folder: URL) async throws -> String {
    _ = try await core.callTool(name: "alethe_delegate", arguments: [
        "tasks": ["show me the folder"], "cwd": .string(folder.path), "timeoutSeconds": 30,
    ], planner: nil)
    return try #require(await core.snapshot().jobs.first?.id)
}

@Suite(.timeLimit(.minutes(1))) struct OrchestratorActivityTests {
    @Test func theCoreServesAndEmitsWhatItsWorkerStreamed() async throws {
        let folder = try temporaryDirectory("stream")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore(try streamingCodex(in: folder))
        let collected = Collected()
        let updates = await core.activityUpdates()
        let reader = Task { for await update in updates { collected.add(update) } }
        let jobID = try await delegate(core, in: folder)
        _ = try await core.callTool(name: "alethe_check", arguments: ["wait": true, "timeoutMs": 20_000], planner: nil)

        let served = await core.jobActivity(jobID)
        let ids = served.items.map(\.id)
        #expect(ids.starts(with: ["turn:turn-1:started", "exec-1", "msg-1"]))
        let command = served.items.first { $0.id == "exec-1" }
        #expect(command?.kind == .command && command?.text == "ls -la")
        #expect(command?.state == .done && command?.exitCode == 0 && command?.detail == "total 0")
        #expect(served.items.first { $0.id == "msg-1" }?.text == "done")
        #expect(served.items.last?.text == "Turn completed")

        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !collected.all.flatMap(\.items).contains(where: { $0.id == "msg-1" }), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        reader.cancel()
        let emitted = collected.all.filter { $0.jobID == jobID }.flatMap(\.items).map(\.id)
        #expect(emitted.contains("exec-1") && emitted.contains("msg-1"))
        await core.shutdown()
    }

    @Test func aBurstOfDeltasReachesObserversInFewUpdates() async throws {
        let folder = try temporaryDirectory("burst")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore(Launcher(kind: WorkerAgent.codex, program: URL(filePath: "/bin/sleep"), arguments: ["60"]))
        let jobID = try await delegate(core, in: folder)
        let collected = Collected()
        let updates = await core.activityUpdates()
        let reader = Task { for await update in updates { collected.add(update) } }
        for number in 0..<50 {
            let delta: OrderedJSON = ["itemId": "m", "delta": .string("\(number) ")]
            await core.recordActivity(ActivityFixture.notify("item/agentMessage/delta", delta), jobID: jobID)
        }
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while collected.all.isEmpty, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: ActivityLimits.flushEvery * 3)
        reader.cancel()
        let seen = collected.all
        #expect(!seen.isEmpty && seen.count <= 3, "\(seen.count) updates")
        #expect(seen.last?.jobID == jobID)
        #expect(seen.last?.items.first?.text.hasSuffix("49 ") == true)
        #expect(await core.jobActivity(jobID).items.map(\.id) == ["m"])
        await core.shutdown()
    }

    @Test func aForgottenJobTakesItsActivityAlong() async throws {
        let folder = try temporaryDirectory("forget")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore(Launcher(kind: WorkerAgent.codex, program: URL(filePath: "/bin/sleep"), arguments: ["60"]))
        let jobID = try await delegate(core, in: folder)
        await core.recordActivity(ActivityFixture.notify("turn/started", ["turn": ["id": "t1"]]), jobID: jobID)
        #expect(await core.jobActivity(jobID).items.count == 1)
        await core.forgetJobs([jobID])
        #expect(await core.jobActivity(jobID) == JobActivity(jobID: jobID))
        await core.shutdown()
    }
}
