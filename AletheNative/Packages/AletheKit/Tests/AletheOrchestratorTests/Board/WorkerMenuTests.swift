import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

@Suite struct WorkerMenuTests {
    @Test func aDelegatedWorkerStillAtWorkCanBeOpenedStoppedAndRestarted() {
        for status in [JobStatus.queued, .running, .blocked] {
            let job = boardJob("job-07", run: "run-03", status: status)
            #expect(WorkerMenuItem.items(for: job) == [.open, .stop, .restart], "\(status)")
        }
    }

    @Test func aDelegatedWorkerThatEndedCanOnlyBeOpenedAndRestarted() {
        for status in [JobStatus.done, .failed, .cancelled, .released, .interrupted] {
            let job = boardJob("job-07", run: "run-03", status: status)
            #expect(WorkerMenuItem.items(for: job) == [.open, .restart], "\(status)")
        }
    }

    @Test func aSubagentOrShellInsideThePlannerCanOnlyBeOpened() {
        var native = boardJob("job-07", run: "run-03", status: .running)
        native.native = true
        #expect(WorkerMenuItem.items(for: native) == [.open])
    }

    @Test func aRedoneWorkerLeavesTheBoardButItsSpendStillCounts() {
        var failed = boardJob("job-01", run: "run-a", planner: "pty-1", status: .failed, costUSD: 0.5)
        failed.supersededBy = "job-02"
        let redone = boardJob("job-02", run: "run-b", planner: "pty-1", status: .done, costUSD: 0.25)
        let lead = Planner(id: "pty-1", label: "lead", agent: "claude")
        let group = PlannerGroup.group(jobs: [failed, redone], planners: [lead]).first
        #expect(group?.jobs.map(\.id) == ["job-02"])
        #expect(group?.runs.map(\.id) == ["run-b"])
        #expect(group?.state == .finished)
        #expect(group?.counts == RunCounts([.finished: 1]))
        #expect(group?.superseded.map(\.id) == ["job-01"])
        let spend = AgentSpend.aggregate((group?.jobs ?? []) + (group?.superseded ?? []))
        #expect(spend.first?.costUSD == 0.75)
    }
}
