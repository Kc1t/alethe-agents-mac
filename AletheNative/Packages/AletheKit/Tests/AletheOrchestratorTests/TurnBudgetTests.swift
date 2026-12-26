import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private func temporaryDirectory(_ tag: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "alethe-budget-\(tag)-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func budgetCodex(in folder: URL) throws -> Launcher {
    let script = folder.appending(path: "budget-codex.sh")
    try """
    n=0
    while IFS= read -r line; do
      case "$line" in
        *'"method":"thread/start"'*|*'"method":"thread/resume"'*)
          printf '{"id":2,"result":{"thread":{"id":"thread-1"}}}\\n' ;;
        *'"method":"turn/start"'*)
          n=$((n+1))
          printf '%s\\n' "$line" >> "\(folder.appending(path: "turns.txt").path)"
          printf '{"method":"turn/started","params":{"turn":{"id":"turn-%s"}}}\\n' "$n"
          printf '{"method":"item/completed","params":{"item":{"type":"agentMessage","text":"wrote %s"}}}\\n' "$n"
          case "$line" in *SLOWTASK*) sleep 30 ;; *PAUSETASK*) sleep 1.2 ;; esac
          printf '{"method":"turn/completed","params":{}}\\n' ;;
      esac
    done
    """.write(to: script, atomically: true, encoding: .utf8)
    return Launcher(kind: WorkerAgent.codex, program: URL(filePath: "/bin/sh"), arguments: [script.path])
}

private func steeredClaude() -> Launcher {
    let script = #"""
    while IFS= read -r line; do
      case "$line" in
        *'"subtype":"interrupt"'*)
          printf '{"type":"result","is_error":false,"result":""}\n' ;;
        *STEERED*) : ;;
        *)
          printf '{"type":"system","subtype":"init","session_id":"session-1"}\n'
          printf '{"type":"assistant","message":{"content":[{"type":"text","text":"half done"}]}}\n' ;;
      esac
    done
    """#
    return Launcher(kind: WorkerAgent.claude, program: URL(filePath: "/bin/sh"), arguments: ["-c", script])
}

private func makeCore(_ launcher: Launcher, store: OrchestratorJobStore? = nil) -> OrchestratorCore {
    var configured = WorkerLaunchers()
    configured.set(launcher)
    return OrchestratorCore(configuration: .init(
        launchers: configured, store: store, uncommittedDiff: { _ in nil }, terminationGrace: .milliseconds(500)
    ))
}

private func call(_ core: OrchestratorCore, _ name: String, _ arguments: OrderedJSON) async throws
    -> OrderedJSONObject {
    let body: OrderedJSON = [
        "jsonrpc": "2.0", "id": 10, "method": "tools/call",
        "params": ["name": .string(name), "arguments": arguments],
    ]
    let raw = try #require(await OrchestratorMCP.handle(body: body.compactRendered(), planner: nil, handler: core))
    let result = try #require(try OrderedJSON.parse(raw).objectValue?["result"]?.objectValue)
    let text = try #require(result["content"]?.arrayValue?.first?.objectValue?["text"]?.stringValue)
    if result["isError"] == true { return ["error": .string(text)] }
    return (try? OrderedJSON.parse(text).objectValue) ?? ["raw": .string(text)]
}

private func delegate(_ core: OrchestratorCore, _ task: String, in folder: URL, seconds: Int,
                      agent: String = WorkerAgent.codex) async throws {
    _ = try await call(core, "alethe_delegate", [
        "tasks": [.string(task)], "agent": .string(agent), "cwd": .string(folder.path),
        "timeoutSeconds": .integer(seconds),
    ])
}

private func send(_ core: OrchestratorCore, _ message: String) async throws -> OrderedJSONObject {
    try await call(core, "alethe_send", ["jobId": "job-01", "message": .string(message)])
}

private func waitForJob(_ core: OrchestratorCore, within seconds: Int = 6, _ condition: (Job) -> Bool) async throws
    -> Job {
    let deadline = ContinuousClock.now + .seconds(seconds)
    while ContinuousClock.now < deadline {
        if let job = await core.job("job-01"), condition(job) { return job }
        try await Task.sleep(for: .milliseconds(50))
    }
    Issue.record("job-01 never reached the expected state")
    return try #require(await core.job("job-01"))
}

private func turns(in folder: URL) -> [String] {
    let text = (try? String(contentsOf: folder.appending(path: "turns.txt"), encoding: .utf8)) ?? ""
    return text.split(separator: "\n").map(String.init)
}

private let statedBudget = #"[Alethe] Time budget: 2 s from now. Write your answer by 1 s; anything not written "#
    + #"when the budget ends is lost.\n\n"#

private func budgeted(_ timeoutMs: UInt64?) -> Job {
    Job(id: "job-07", plannerID: "tab-1", agent: WorkerAgent.codex, runID: "run-03", runLabel: nil,
        spec: "s", cwd: "/r", status: .failed, timeoutMs: timeoutMs)
}

@Suite(.timeLimit(.minutes(1))) struct TurnBudgetTests {
    @Test func theFirstTurnStatesTheBudgetAndAFollowUpDoesNot() async throws {
        let folder = try temporaryDirectory("stated")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore(try budgetCodex(in: folder))
        try await delegate(core, "review the diff", in: folder, seconds: 2)
        _ = try await waitForJob(core) { $0.status == .done }
        _ = try await send(core, "and the tests")
        _ = try await waitForJob(core) { $0.status == .done && $0.report == "wrote 2" }
        await core.shutdown()

        let sent = turns(in: folder)
        #expect(sent.count == 2)
        #expect(sent.first?.contains(statedBudget) == true, "\(sent.first ?? "")")
        #expect(sent.first?.contains("review the diff") == true)
        #expect(sent.last?.contains("Time budget") == false, "\(sent.last ?? "")")
    }

    @Test func aWorkerWithoutABudgetGetsItsTaskAsIs() async throws {
        let folder = try temporaryDirectory("unlimited")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore(try budgetCodex(in: folder))
        try await delegate(core, "review the diff", in: folder, seconds: 0)
        _ = try await waitForJob(core) { $0.status == .done }
        await core.shutdown()
        #expect(turns(in: folder).first?.contains("Time budget") == false)
    }

    @Test func aFollowUpGetsABudgetOfItsOwnAndKeepsWhatItWrote() async throws {
        let folder = try temporaryDirectory("overrun")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore(try budgetCodex(in: folder))
        try await delegate(core, "start", in: folder, seconds: 2)
        _ = try await waitForJob(core) { $0.status == .done }
        try await Task.sleep(for: .milliseconds(2500))

        #expect(try await send(core, "SLOWTASK")["sent"] == "job-01")
        let job = try await waitForJob(core) { $0.settled }
        #expect(job.status == .failed)
        #expect(job.outcome == "timeout")
        #expect(job.report == "worker passed its 2s budget and was stopped. What it had written by then:\n\nwrote 2")
        await core.shutdown()
    }

    @Test func aFollowUpThatEndsWithinItsOwnBudgetIsNotStopped() async throws {
        let folder = try temporaryDirectory("in-time")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore(try budgetCodex(in: folder))
        try await delegate(core, "start", in: folder, seconds: 2)
        _ = try await waitForJob(core) { $0.status == .done }
        try await Task.sleep(for: .milliseconds(1600))

        _ = try await send(core, "PAUSETASK")
        let job = try await waitForJob(core) { $0.settled && $0.report != "wrote 1" }
        #expect(job.status == .done)
        #expect(job.outcome == "succeeded")
        #expect(job.report == "wrote 2")
        await core.shutdown()
    }

    @Test func aTurnFromTheInboxGetsABudgetOfItsOwn() async throws {
        let folder = try temporaryDirectory("inbox")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore(try budgetCodex(in: folder))
        try await delegate(core, "PAUSETASK first", in: folder, seconds: 2)
        _ = try await waitForJob(core) { $0.threadID != nil && $0.status == .running }
        #expect(try await send(core, "PAUSETASK second")["queued"] == "job-01")

        let job = try await waitForJob(core) { $0.settled && $0.report != "wrote 1" }
        #expect(job.status == .done)
        #expect(job.outcome == "succeeded")
        #expect(job.report == "wrote 2")
        await core.shutdown()
    }

    @Test func aSteeredClaudeTurnKeepsWhatItHadWrittenWhenTheBudgetEnds() async throws {
        let folder = try temporaryDirectory("steer")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore(steeredClaude())
        try await delegate(core, "start", in: folder, seconds: 2, agent: WorkerAgent.claude)
        _ = try await waitForJob(core) { $0.threadID != nil && $0.reply.contains("half done") }

        let steered = try await call(core, "alethe_steer", ["jobId": "job-01", "message": "STEERED now"])
        #expect(steered["steered"] == "job-01", "\(steered)")
        let job = try await waitForJob(core) { $0.settled }
        #expect(job.outcome == "timeout")
        #expect(job.report == "worker passed its 2s budget and was stopped. What it had written by then:\n\nhalf done")
        await core.shutdown()
    }

    @Test func theBudgetIsSavedAndRestored() throws {
        for timeoutMs in [UInt64?.some(1_800_000), nil] {
            let saved = budgeted(timeoutMs).record
            #expect(saved.objectValue?["timeoutMs"]?.uint64Value == timeoutMs ?? 0)
            #expect(Job(record: saved)?.timeoutMs == timeoutMs)
        }
        var legacy = try #require(budgeted(nil).record.objectValue)
        legacy["timeoutMs"] = nil
        #expect(Job(record: .object(legacy))?.timeoutMs == OrchestratorLimits.defaultJobTimeoutMs)
    }

    @Test func theBudgetSurvivesARestart() async throws {
        let folder = try temporaryDirectory("restart")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: OrchestratorJobStore.fileName)
        let first = makeCore(try budgetCodex(in: folder), store: OrchestratorJobStore(url: url))
        try await delegate(first, "start", in: folder, seconds: 2)
        _ = try await waitForJob(first) { $0.status == .done }
        await first.shutdown()

        let second = makeCore(try budgetCodex(in: folder), store: OrchestratorJobStore(url: url))
        await second.restore()
        #expect(await second.job("job-01")?.timeoutMs == 2000)
        #expect(try await send(second, "SLOWTASK")["revived"] == "job-01")
        let job = try await waitForJob(second) { $0.settled }
        #expect(job.outcome == "timeout")
        #expect(job.report.hasPrefix("worker passed its 2s budget and was stopped"))
        await second.shutdown()
    }
}
