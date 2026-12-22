@testable import AletheAgents
import Foundation
import Testing

@Suite struct AgentQuestionTests {
    private static let permission = """
         alethe — Alethe Report Tool: (MCP)
        ●
         Do you want to proceed?
         ❯ 1. Yes
           2. Yes, and don't ask again for this tool
           3. No
         Esc to cancel · Tab to amend
        """

    @Test func aQuestionForThePersonIsKnownByItsMenu() {
        let trust = "Quick safety check: is this a project you trust?\n❯ No, exit\n  Yes, I trust this folder"
        let codex = "Would you like to run the following command?\n› 1. Yes, proceed (y)\n  2. No (esc)"
        let hooks = "Hooks need review\n› 1. Review hooks\n  2. Trust all\n  enter confirm · esc skip"
        let choice = "Which port?\n❯ 2. 8080\nEnter to select · Esc to cancel"
        let second = "│ Do you want to proceed?\n│   1. Yes\n│ ❯ 2. No"
        for screen in [Self.permission, trust, codex, hooks, choice, second, "Allow once   Reject"] {
            #expect(AgentQuestion.isOpen(on: screen), "\(screen)")
        }
    }

    @Test func anAgentThatWorksOrIsIdleAsksNothing() {
        for screen in ["› Ask Codex to do anything\n? for shortcuts", "> \n  ? for shortcuts", "", "● Reading 11. Yes",
                       "1. Yes, it works\n2. The test is new\n❯ ", "✻ Working… (esc to interrupt)"] {
            #expect(!AgentQuestion.isOpen(on: screen), "\(screen)")
        }
    }

    @Test func aBlinkingScreenIsReadEveryFiveSeconds() {
        var questions = OpenQuestions(), reads = 0
        let start = ContinuousClock.now
        func isOpen(after seconds: Double, quiet: Double, _ screen: String) -> Bool {
            questions.isOpen(in: "a", quietFor: .seconds(quiet), at: start + .seconds(seconds)) {
                reads += 1
                return screen
            }
        }
        #expect(!isOpen(after: 0, quiet: 0.3, "Working"))
        #expect(!isOpen(after: 2, quiet: 0.3, Self.permission))
        #expect(reads == 1)
        #expect(isOpen(after: 5, quiet: 0.3, Self.permission))
        #expect(isOpen(after: 9, quiet: 0.3, "Working"))
        #expect(!isOpen(after: 10, quiet: 0.3, "Working"))
        #expect(reads == 3)
    }

    @Test func aScreenThatDidNotChangeIsReadOnce() {
        var questions = OpenQuestions(), reads = 0
        let start = ContinuousClock.now
        func read(after seconds: Double, quiet: Double) {
            _ = questions.isOpen(in: "a", quietFor: .seconds(quiet), at: start + .seconds(seconds)) {
                reads += 1
                return Self.permission
            }
        }
        read(after: 0, quiet: 0.1)
        read(after: 6, quiet: 6.1)
        #expect(reads == 2, "the first reading may have come before the last change was drawn")
        read(after: 60, quiet: 60.1)
        #expect(reads == 2)
        read(after: 70, quiet: 5)
        #expect(reads == 3)
    }
}
