@testable import AletheAgents
import Testing

@Suite struct TypedDraftTests {
    private func isOpen(_ inputs: String..., after pause: Double = 60) -> Bool {
        var draft = TypedDraft()
        for input in inputs { draft.input(input, at: 100) }
        return draft.isOpen(at: 100 + pause)
    }

    @Test func textStaysOpenUntilItIsSentOrCleared() {
        #expect(isOpen("fix the"))
        #expect(!isOpen("fix the", "\r"))
        #expect(!isOpen("fix", "\u{3}"))
        #expect(!isOpen("fix", "\u{1B}[99;5u"))
        #expect(!isOpen("ab", "\u{7F}\u{7F}"))
        #expect(isOpen("abc", "\u{7F}"))
    }

    @Test func aPastedReturnDoesNotSendIt() {
        #expect(isOpen("\u{1B}[200~one\rtwo\r\u{1B}[201~"))
        #expect(!isOpen("\u{1B}[200~one\rtwo\u{1B}[201~", "\r"))
    }

    @Test func aRecalledPromptCountsAsText() {
        #expect(isOpen("\u{1B}[A"))
        #expect(isOpen("\u{1B}OA"))
        #expect(isOpen("\u{1B}\r"))
    }

    @Test func theEscapeKeyDoesNotHideWhatIsTypedNext() {
        for text in ["Ports", "Open", "[x]", "_a", "Xcode"] { #expect(isOpen("\u{1B}", text)) }
        #expect(isOpen("\u{1B}", "P", "o", "r", "t"))
    }

    @Test func whatTheTerminalAnswersIsNotTyping() {
        #expect(!isOpen("\u{1B}[I", "\u{1B}[O", "\u{1B}[?62;4c", "\u{1B}[24;80R", after: 0))
        #expect(!isOpen("\u{1B}[<35;10;12M", "\u{1B}[<0;1;1m", after: 0))
        #expect(!isOpen("\u{1B}]11;rgb:0/0/0\u{1B}\\", "\u{1B}P>|ghostty\u{1B}\\", "\u{1B}]10;x\u{7}", after: 0))
    }

    @Test func aKeyThatAnsweredAMenuIsNoDraft() {
        #expect(isOpen("2", after: 1))
        for key in ["2", "y"] { #expect(!isOpen(key)) }
        #expect(isOpen("2x"))
        #expect(isOpen("\u{16}"))
        #expect(isOpen("\u{1B}", after: 1))
        #expect(!isOpen("\u{1B}"))
    }

    @Test func textLeftAfterThePromptIsSeenAtOnce() {
        var draft = TypedDraft()
        draft.input("\u{1B}[200~go\u{1B}[201~", at: 0)
        draft.input("\r", at: 0)
        #expect(!draft.hasText)
        draft.input("h", at: 1)
        #expect(draft.hasText)
    }

    @Test func aRecentKeyKeepsItOpenForAMoment() {
        #expect(isOpen("a", "\u{7F}", after: 1))
        #expect(!isOpen("a", "\u{7F}", after: 6))
    }
}
