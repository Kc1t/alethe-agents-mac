import AletheIntegrations
@testable import AletheOrchestrator
import Testing

private func job(
    _ id: String = "j", run runID: String = "run-01", agent: String = "codex", status: JobStatus = .done,
    outcome: String? = nil, supersededBy: String? = nil
) -> JobSnapshot {
    JobSnapshot(id: id, plannerID: "chat-1", agent: agent, runID: runID, runLabel: nil, spec: "task", cwd: "/w",
                status: status, outcome: outcome, supersededBy: supersededBy)
}

@Suite struct ChatOrchestrationRunsTests {
    @Test func aUsageLimitIsToldFromOtherFailures() {
        let limited = job(status: .failed, outcome: "You've hit your usage limit")
        #expect(ChatOrchestrationRuns.failureReason(limited) == .limit)
        #expect(ChatOrchestrationRuns.failureReason(job(status: .failed, outcome: "exit 1")) == .error)
        #expect(ChatOrchestrationRuns.failureReason(job(status: .cancelled)) == .stopped)
        #expect(ChatOrchestrationRuns.failureReason(job(status: .interrupted, outcome: "HTTP 429")) == .limit)
        #expect(ChatOrchestrationRuns.failureReason(job(status: .done)) == nil)
        var rejected = job(status: .failed, outcome: "exit 1")
        rejected.quota = ["status": "rejected"]
        #expect(ChatOrchestrationRuns.failureReason(rejected) == .limit)
    }

    @Test func runsAreOrderedByNumberNotByText() {
        #expect(ChatOrchestrationRuns.runNumber("run-100") > ChatOrchestrationRuns.runNumber("run-99"))
        #expect(ChatOrchestrationRuns.runNumber("run-07") == 7)
        #expect(ChatOrchestrationRuns.runNumber("other") == 0)
        #expect(ChatOrchestrationRuns.runNumber("run-\u{0663}") == 0)
    }

    @Test func thePinnedBarCountsLikeWindows() {
        var waiting = job("w", status: .running)
        waiting.pendingApproval = ["kind": "command"]
        let jobs = [
            job("a", status: .running), job("b", status: .queued), job("c", status: .done), waiting,
            job("d", status: .blocked), job("e", status: .released), job("f", status: .failed, supersededBy: "g"),
            JobSnapshot(id: "x", plannerID: "pty-1", agent: "codex", runID: "run-01", runLabel: nil, spec: "s",
                        cwd: "/w", status: .running),
        ]
        let activity = ChatOrchestrationRuns.activity(of: "chat-1", in: OrchestratorSnapshot(jobs: jobs))
        #expect(activity.total == 5)
        #expect(activity.running == 3)
        #expect(activity.settled == 1)
        #expect(activity.blocked == 2)
    }

    @Test func aWorkersSnapshotCarriesItsOwnModelAndEffort() {
        var worker = Job(id: "job-01", plannerID: "chat-1", agent: "codex", runID: "run-01", runLabel: nil,
                         spec: "s", cwd: "/")
        worker.model = "gpt-5.5"
        worker.effort = "high"
        let snapshot = worker.snapshot(nowMs: 0)
        #expect(snapshot.model == "gpt-5.5")
        #expect(snapshot.effort == "high")
        #expect(snapshot.json.objectValue?["model"] == nil)
    }

    @Test func earlierRunsListTheirFailedWorkersWithWhoTookOver() {
        let failed = job("a", status: .failed, outcome: "rate limit", supersededBy: "b")
        let takeover = job("b", run: "run-02", agent: "claude")
        let attempts = ChatOrchestrationRuns.earlierAttempts([failed, takeover], run: "run-02")
        #expect(attempts.count == 1)
        #expect(attempts.first?.reason == .limit)
        #expect(attempts.first?.takenBy?.id == "b")
        let stopped = job("c", status: .cancelled)
        #expect(ChatOrchestrationRuns.earlierAttempts([stopped], run: "run-02").isEmpty)
    }

    @Test func aRetryIsOfferedOnlyForTheLatestSettledRunWithUntakenFailures() {
        let failed = job("a", status: .failed, outcome: "usage limit")
        let running = job("c", status: .running)
        #expect(ChatOrchestrationRuns.retryCandidates(run: [failed], planner: [failed]) == [failed])
        #expect(ChatOrchestrationRuns.retryCandidates(run: [failed, running], planner: [failed, running]).isEmpty)
        let later = job("d", run: "run-02")
        #expect(ChatOrchestrationRuns.retryCandidates(run: [failed], planner: [failed, later]).isEmpty)
        #expect(ChatOrchestrationRuns.retryPrompt([failed], agent: "claude").contains("1. task"))
        #expect(ChatOrchestrationRuns.retryPrompt([failed], agent: "claude")
            .hasPrefix("These 1 delegated tasks did not finish. Delegate them again to claude workers"))
    }

    @Test func aWorkerWaitingOnThePersonIsBlocked() {
        var waiting = job(status: .running)
        waiting.pendingApproval = ["kind": "command"]
        #expect(ChatOrchestrationRuns.phase(of: waiting) == .blocked)
        #expect(ChatOrchestrationRuns.phase(of: job(status: .released)) == .done)
        #expect(ChatOrchestrationRuns.phase(of: job(status: .interrupted)) == .stopped)
        #expect(ChatOrchestrationRuns.phase(of: job(status: .failed)) == .failed)
    }
}
