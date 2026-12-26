@testable import AletheModel
import Foundation
import Testing

struct ResourcePolicyIdleTests {
    private let now: TimeInterval = 1_000_000
    private let policy = ResourcePolicy(mode: .idle)

    private func agent(_ change: (inout TerminalRuntime) -> Void = { _ in }) -> [TerminalRuntime] {
        var runtime = TerminalRuntime(tab: TabID(rawValue: "agent"), isShell: false, isMounted: false, isFocused: false,
                                      lastOutput: 1, startedAt: 1, lastUsed: 1, memoryMB: 100)
        change(&runtime)
        return [runtime]
    }

    private func picked(_ runtimes: [TerminalRuntime]) -> Bool {
        ResourceSupervision.candidates(runtimes, policy: policy, now: now) == [TabID(rawValue: "agent")]
    }

    @Test func aQuietHiddenAgentWithASavedConversationIsPicked() {
        #expect(picked(agent()))
    }

    @Test func aWorkingAgentIsKept() {
        #expect(!picked(agent { $0.isWorking = true }))
    }

    @Test func anAgentWaitingForAnAnswerIsKept() {
        #expect(!picked(agent { $0.waitsForAnswer = true }))
    }

    @Test func anAgentWithoutASavedConversationIsKept() {
        #expect(!picked(agent { $0.hasSavedSession = false }))
    }

    @Test func aPlannerWithWorkersStillRunningIsKept() {
        #expect(!picked(agent { $0.hasBusyWorkers = true }))
    }

    @Test func anAgentThatPrintedRecentlyIsKept() {
        #expect(!picked(agent { $0.lastOutput = 999_400 }))
    }

    @Test func aShellIsJudgedOnlyByItsQuietTime() {
        let shell = agent {
            $0.isShell = true
            $0.hasSavedSession = false
            $0.isWorking = true
        }
        #expect(picked(shell))
    }
}
