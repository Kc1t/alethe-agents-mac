import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite("Switching between a terminal and a chat")
struct ChatTerminalSwitchTests {
    private typealias Support = ClaudeStreamSupport

    @Test func onlyAClaudeOrCodexTabWithASessionCanSwitch() {
        let shell = ChatTerminalSwitch.session(agent: "shell", sessionId: "s1", cwd: "/repo", projectId: "p1",
                                               title: nil)
        let fresh = ChatTerminalSwitch.session(agent: "claude", sessionId: nil, cwd: "/repo", projectId: "p1",
                                               title: nil)
        let blank = ChatTerminalSwitch.session(agent: "codex", sessionId: "  ", cwd: "/repo", projectId: "p1",
                                               title: nil)
        let resumable = ChatTerminalSwitch.session(agent: "codex", sessionId: "s1", cwd: "/repo", projectId: "p1",
                                                   title: "Fix")
        #expect(shell == nil)
        #expect(fresh == nil)
        #expect(blank == nil)
        #expect(resumable == ChatSessionImport(agent: .codex, cwd: "/repo", projectId: "p1", sessionId: "s1",
                                               title: "Fix"))
        #expect(ChatTerminalSwitch.canSwitch(tabCount: 1, session: resumable))
        #expect(!ChatTerminalSwitch.canSwitch(tabCount: 2, session: resumable))
        #expect(!ChatTerminalSwitch.canSwitch(tabCount: 1, session: fresh))
    }

    @Test func theChatKeepsTheTerminalSessionAndItsHistory() {
        let session = ChatSessionImport(agent: .claude, cwd: "/repo", projectId: "p1", sessionId: "session-1")
        let transcript = [
            #"{"type":"user","timestamp":"2026-12-08T10:00:00Z","message":{"role":"user","content":"fix the build"}}"#,
            #"{"type":"assistant","timestamp":"2026-12-08T10:00:05Z","#
                + #""message":{"model":"claude-opus-5-5","content":[{"type":"text","text":"done"}]}}"#,
        ].map(Support.object)
        let conversation = ChatTerminalSwitch.conversation(session, id: "chat-1", permissionMode: .standard,
                                                           now: 5, transcript: transcript)
        #expect(conversation.sessionId == "session-1")
        #expect(conversation.projectId == "p1")
        #expect(conversation.model == "opus")
        #expect(conversation.title == "fix the build")
        #expect(conversation.messages.map(\.role) == ["user", "assistant"])
        #expect(conversation.resolvedModel == "claude-opus-5-5")
    }

    @Test func aCodexSessionStartsWithoutHistoryAndANamedTerminalKeepsItsName() {
        let codex = ChatSessionImport(agent: .codex, cwd: "/repo", projectId: nil, sessionId: "0193abcdef12")
        let untitled = ChatTerminalSwitch.conversation(codex, id: "chat-2", permissionMode: .standard, now: 5)
        #expect(untitled.title == "0193abcd")
        #expect(untitled.model.isEmpty)
        #expect(untitled.messages.isEmpty)
        let named = ChatSessionImport(agent: .claude, cwd: "/repo", projectId: nil, sessionId: "s", title: " API ")
        #expect(ChatTerminalSwitch.conversation(named, id: "chat-3", permissionMode: .plan, now: 5).title == "API")
    }

    @Test func aSessionAlreadyInAChatIsReused() {
        var shown = ChatConversation(id: "chat-9", agent: .claude, title: "x", cwd: "/repo", model: "opus",
                                     createdAt: 0)
        shown.sessionId = "session-1"
        let session = ChatSessionImport(agent: .claude, cwd: "/repo", projectId: nil, sessionId: "session-1")
        #expect(ChatTerminalSwitch.existing(session, in: [shown]) == "chat-9")
        let other = ChatSessionImport(agent: .claude, cwd: "/repo", projectId: nil, sessionId: "session-2")
        #expect(ChatTerminalSwitch.existing(other, in: [shown]) == nil)
    }

    @Test func aRunningTerminalHoldsItsSession() {
        #expect(ChatTerminalSwitch.isHeld("session-1", byTerminals: [nil, "session-1"]))
        #expect(!ChatTerminalSwitch.isHeld("session-1", byTerminals: ["session-2"]))
        #expect(!ChatTerminalSwitch.isHeld(nil, byTerminals: [nil]))
    }

    @Test func onlyASavedSessionInAProjectOpensInATerminal() {
        var conversation = ChatConversation(id: "chat-1", agent: .claude, title: String(repeating: "a", count: 40),
                                            cwd: "/repo", model: "opus", createdAt: 0)
        #expect(!ChatTerminalSwitch.canOpenInTerminal(conversation, busy: false))
        conversation.sessionId = "session-1"
        #expect(!ChatTerminalSwitch.canOpenInTerminal(conversation, busy: false))
        conversation.projectId = "p1"
        #expect(ChatTerminalSwitch.canOpenInTerminal(conversation, busy: false))
        #expect(!ChatTerminalSwitch.canOpenInTerminal(conversation, busy: true))
        conversation.openedInTerminalAt = 10
        #expect(!ChatTerminalSwitch.canOpenInTerminal(conversation, busy: false))
        #expect(ChatTerminalSwitch.terminalTitle(conversation).count == ChatTerminalSwitch.terminalNameLength)
    }

    @Test func theSwitchShowsTheChatInThePaneOrClosesItWhenShownElsewhere() {
        let fresh = ChatTerminalSwitch.outcome(found: "pending", pending: "pending", shownElsewhere: ["pending"])
        #expect(fresh == ChatSwitchOutcome(conversationId: "pending", closesPane: false))
        let reused = ChatTerminalSwitch.outcome(found: "chat-9", pending: "pending", shownElsewhere: ["chat-3"])
        #expect(reused == ChatSwitchOutcome(conversationId: "chat-9", closesPane: false))
        let shown = ChatTerminalSwitch.outcome(found: "chat-9", pending: "pending", shownElsewhere: ["chat-9"])
        #expect(shown == ChatSwitchOutcome(conversationId: "chat-9", closesPane: true))
    }

    @Test func aConversationInATerminalStaysLockedAfterSavingAndLoading() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "alethe-chat-lock-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        var conversation = ChatConversation(id: "chat-1", agent: .claude, title: "x", cwd: "/repo", model: "opus",
                                            createdAt: 0)
        conversation.sessionId = "session-1"
        conversation.openedInTerminalAt = 1_700_000_000_123
        let store = ChatStore(directory: directory)
        try await store.saveIndex(ChatIndex(entries: [ChatIndexEntry(conversation: conversation)]))
        let loaded = try await store.loadIndex().entries.first?.conversation
        #expect(loaded?.openedInTerminalAt == 1_700_000_000_123)
        #expect(loaded.map { ChatTerminalSwitch.canOpenInTerminal($0, busy: false) } == false)
    }
}
