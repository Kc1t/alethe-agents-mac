import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private func finishedJob(worktree: String? = nil, approvalPolicy: String = #""never""#,
                         timeoutMs: UInt64? = 900_000) -> Job {
    var job = Job(id: "job-07", plannerID: "planner-a", agent: WorkerAgent.claude, runID: "run-03",
                  runLabel: "fix the parser", spec: "Make the parser accept trailing commas.",
                  cwd: worktree ?? "/repo/app", status: .failed, worktree: worktree, timeoutMs: timeoutMs,
                  approvalPolicy: approvalPolicy, webSearch: true)
    job.threadID = "thread-1"
    return job
}

private func settled(_ core: OrchestratorCore, count: Int) async throws -> [JobSnapshot] {
    let deadline = ContinuousClock.now + .seconds(20)
    while ContinuousClock.now < deadline {
        let jobs = await core.snapshot().jobs
        if jobs.count == count, jobs.allSatisfy({ $0.status.settled }) { return jobs }
        try await Task.sleep(for: .milliseconds(10))
    }
    Issue.record("\(count) workers never settled")
    return await core.snapshot().jobs
}

@Suite(.timeLimit(.minutes(1))) struct WorkerRestartTests {
    @Test func aRestartRepeatsTheOriginalRequest() {
        let arguments = OrchestratorCore.restartArguments(finishedJob())
        #expect(arguments["tasks"] == ["Make the parser accept trailing commas."])
        #expect(arguments["agent"] == "claude")
        #expect(arguments["cwd"] == "/repo/app")
        #expect(arguments["label"] == "fix the parser")
        #expect(arguments["isolate"] == false)
        #expect(arguments["askForApproval"] == false)
        #expect(arguments["webSearch"] == true)
        #expect(arguments["timeoutSeconds"]?.uint64Value == 900)
    }

    @Test func anIsolatedWorkerRestartsInAFreshWorktreeOfTheSameRepository() {
        let job = finishedJob(worktree: "/repo/.alethe/worktrees/job-07-a1b2c3",
                              approvalPolicy: #"{"granular":{"sandbox_approval":true}}"#, timeoutMs: nil)
        let arguments = OrchestratorCore.restartArguments(job)
        #expect(arguments["cwd"] == "/repo")
        #expect(arguments["isolate"] == true)
        #expect(arguments["askForApproval"] == true)
        #expect(arguments["timeoutSeconds"]?.uint64Value == 0)
    }

    @Test func aWorkerRestartsOnTheModelEffortSandboxAndRulesItWasGiven() {
        var job = finishedJob()
        job.agent = WorkerAgent.codex
        job.model = "gpt-6-astra"
        job.effort = "high"
        job.sandbox = "read-only"
        job.rulesName = "Backend"
        let arguments = OrchestratorCore.restartArguments(job)
        #expect(arguments["agent"] == "codex")
        #expect(arguments["model"] == "gpt-6-astra")
        #expect(arguments["effort"] == "high")
        #expect(arguments["readOnly"] == true)
        #expect(arguments["rules"] == "Backend")
    }

    @Test func restartingAFailedWorkerRunsItAgainAndHidesTheOneThatFailed() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "alethe-restart-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = OrchestratorCore(configuration: .init(uncommittedDiff: { _ in nil }))
        await core.registerPlanner(Planner(id: "pty-1", label: "lead", agent: WorkerAgent.claude))
        _ = try await core.callTool(name: "alethe_delegate", arguments: [
            "cwd": .string(folder.path), "tasks": ["fix the parser"], "label": "parser",
        ], planner: "pty-1")
        _ = try await settled(core, count: 1)

        let restarted = try await core.restart("job-01")
        #expect(restarted.objectValue?["accepted"] == 1, "\(restarted)")
        let jobs = try await settled(core, count: 2)
        #expect(jobs.map(\.spec) == ["fix the parser", "fix the parser"])
        #expect(jobs.map(\.plannerID) == ["pty-1", "pty-1"])
        #expect(jobs.map(\.runLabel) == ["parser", "parser"])
        #expect(jobs.map(\.supersededBy) == ["job-02", nil])
        await #expect(throws: OrchestratorToolError.self) { _ = try await core.restart("job-99") }
    }

    @Test func aRedoneWorkerThatGetsMoreWorkIsCurrentAgain() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "alethe-current-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = #"""
        while IFS= read -r line; do
          printf '{"type":"system","subtype":"init","session_id":"session-%s"}\n' "$$"
          printf '{"type":"result","is_error":true,"result":"broke"}\n'
        done
        """#
        var launchers = WorkerLaunchers()
        launchers.set(Launcher(kind: WorkerAgent.claude, program: URL(filePath: "/bin/sh"), arguments: ["-c", script]))
        let core = OrchestratorCore(configuration: .init(launchers: launchers, uncommittedDiff: { _ in nil }))
        await core.registerPlanner(Planner(id: "pty-1", label: "lead", agent: WorkerAgent.claude))
        let task: OrderedJSONObject = ["cwd": .string(folder.path), "tasks": ["fix the parser"], "agent": "claude"]
        _ = try await core.callTool(name: "alethe_delegate", arguments: task, planner: "pty-1")
        _ = try await settled(core, count: 1)
        _ = try await core.callTool(name: "alethe_delegate", arguments: task, planner: "pty-1")
        _ = try await settled(core, count: 2)
        #expect(await core.job("job-01")?.supersededBy == "job-02")
        let more: OrderedJSONObject = ["jobId": "job-01", "message": "again"]
        _ = try await core.callTool(name: "alethe_send", arguments: more, planner: "pty-1")
        #expect(await core.job("job-01")?.supersededBy == nil, "a worker that runs again is current again")
        await core.shutdown()
    }
}
