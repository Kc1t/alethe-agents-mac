@testable import AletheOrchestrator
import Foundation
import Testing

@Suite struct WorkersOnScreenTests {
    private func job(_ id: String, _ status: JobStatus = .running, native: Bool = false) -> JobSnapshot {
        JobSnapshot(id: id, plannerID: "tab-1", agent: "codex", runID: "run-01", runLabel: nil, spec: "work",
                    cwd: "/work", status: status, native: native)
    }

    @Test func workersAlreadyListedWhenTheModeTurnsOnStayOnTheBoard() {
        var plan = WorkersOnScreen()
        plan.enable(true, current: [job("job-01")])
        let first = plan.step([job("job-01"), job("job-02")], enabled: true)
        #expect(first.open.map(\.id) == ["job-02"])
        let again = plan.step([job("job-01"), job("job-02")], enabled: true)
        #expect(again.open.isEmpty)
    }

    @Test func beforeTheFirstSnapshotNothingOpensUntilTheBoardIsKnown() {
        var plan = WorkersOnScreen()
        plan.enable(true, current: nil)
        let first = plan.step([job("job-01")], enabled: true)
        #expect(first.open.isEmpty)
        let second = plan.step([job("job-01"), job("job-02")], enabled: true)
        #expect(second.open.map(\.id) == ["job-02"])
    }

    @Test func nativeAndReleasedWorkersNeverOpenAndReleasedOnesClose() {
        var plan = WorkersOnScreen()
        plan.enable(true, current: [])
        let step = plan.step([job("job-01", native: true), job("job-02", .released), job("job-03", .queued)],
                             enabled: true)
        #expect(step.open.map(\.id) == ["job-03"])
        #expect(step.released == ["job-02"])
    }

    @Test func turnedOffItOpensNothingButStillClosesReleasedPanes() {
        var plan = WorkersOnScreen()
        plan.enable(false, current: [])
        let step = plan.step([job("job-01"), job("job-02", .released)], enabled: false)
        #expect(step.open.isEmpty && step.released == ["job-02"])
        #expect(plan.known == nil)
        plan.enable(true, current: [job("job-01"), job("job-02", .released)])
        let later = plan.step([job("job-01"), job("job-03")], enabled: true)
        #expect(later.open.map(\.id) == ["job-03"])
    }
}

@Suite struct WorkerPlanProgressTests {
    private func plan(_ text: String, _ state: WorkerActivityItem.State?) -> WorkerActivityItem {
        WorkerActivityItem(id: "p-\(text)", seq: 1, at: 1, kind: .plan, text: text, state: state)
    }

    @Test func stepsTakeTheStateTheWorkerReportedAndOthersWaitUntilItFinishes() {
        let items = [plan("  read  THE code ", .done), plan("Write the fix", .running), plan("Other", .failed)]
        let progress = WorkerPlanProgress(plan: ["Read the code", "Write the fix", " ", "Add a test"], items: items,
                                          finished: false)
        #expect(progress.steps.map(\.text) == ["Read the code", "Write the fix", "Add a test"])
        #expect(progress.steps.map(\.state) == [.done, .running, nil])
        #expect(progress.matched == ["p-  read  THE code ", "p-Write the fix"])
        #expect(progress.known)
        let finished = WorkerPlanProgress(plan: ["Add a test"], items: [], finished: true)
        #expect(finished.steps.map(\.state) == [.done] && finished.known)
        #expect(!WorkerPlanProgress(plan: ["Add a test"], items: [], finished: false).known)
    }

    @Test func theLatestLinesSkipBlankOnes() {
        #expect(WorkerPlanProgress.lastLines("one\n\n two  \nthree\n", count: 2) == [" two", "three"])
    }
}
