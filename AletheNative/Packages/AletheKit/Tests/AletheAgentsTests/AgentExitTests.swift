import AletheAgents
import Testing

@Suite struct AgentExitTests {
    private func exit(_ kind: AgentKind = .claude, resumed: Bool = false, retried: Bool = false,
                      after elapsed: Duration = .seconds(1), code: Int32 = 1) -> AgentExitAction {
        AgentExit(kind: kind, resumed: resumed, alreadyRetried: retried, elapsed: elapsed, code: code).action
    }

    @Test func aMissingCommandKeepsTheConversationInsteadOfOpeningAFreshOne() {
        #expect(exit(resumed: true, code: AgentExit.commandNotFoundCode) == .cliMissing)
        #expect(exit(.codex, code: AgentExit.commandNotFoundCode) == .cliMissing)
        #expect(exit(AgentKind(rawValue: "aider"), code: AgentExit.commandNotFoundCode) == .cliMissing)
    }

    @Test func aResumedAgentThatQuitsAtOnceIsRetriedFreshOnce() {
        #expect(exit(resumed: true) == .retryFresh)
        #expect(exit(.opencode, resumed: true, retried: true) == .exitedImmediately)
    }

    @Test func aResumableAgentThatQuitsAtOnceWithNothingToRetryIsReported() {
        #expect(exit() == .exitedImmediately)
        #expect(exit(.antigravity, code: 0) == .exitedImmediately)
    }

    @Test func lateExitsShellsAndOtherAgentsAreOrdinary() {
        #expect(exit(resumed: true, after: .seconds(30), code: AgentExit.commandNotFoundCode) == .exited)
        #expect(exit(after: .seconds(5)) == .exited)
        #expect(exit(.shell, code: AgentExit.commandNotFoundCode) == .exited)
        #expect(exit(.shell, resumed: true) == .exited)
        #expect(exit(AgentKind(rawValue: "aider")) == .exited)
    }
}
