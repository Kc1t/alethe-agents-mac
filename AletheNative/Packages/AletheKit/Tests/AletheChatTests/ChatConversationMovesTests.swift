import AletheChat
import Foundation
import Testing

@Suite("Moving a conversation")
struct ChatConversationMovesTests {
    private typealias Support = ClaudeStreamSupport

    @Test func continuingInTheOtherAgentCarriesTheConversation() {
        var source = Support.conversation()
        source.projectId = "p1"
        let moved = ChatConversationMoves.continuation(of: source, id: "chat-2", agent: .codex,
                                                       agentLabel: "Claude Code", now: 9)
        #expect(moved.agent == .codex)
        #expect(moved.title == source.title)
        #expect(moved.cwd == source.cwd)
        #expect(moved.projectId == "p1")
        #expect(moved.permissionMode == source.permissionMode)
        #expect(moved.sessionId == nil)
        #expect(moved.model.isEmpty)
        #expect(moved.messages.isEmpty)
        #expect(moved.handoff?.fromId == source.id)
        #expect(moved.handoff?.fromAgent == .claude)
        #expect(moved.handoff?.context == ChatFormat.handoffContext(source, agent: "Claude Code"))
        #expect(ChatConversationMoves.otherAgent(than: .claude) == .codex)
        #expect(ChatConversationMoves.otherAgent(than: .codex) == .claude)
    }

    @Test func aRenameNeedsANonEmptyName() {
        #expect(ChatConversationMoves.renamed("  New name ") == "New name")
        #expect(ChatConversationMoves.renamed("   ") == nil)
    }

    @Test func theExportIsNamedAfterTheTitle() {
        #expect(ChatConversationMoves.exportFileName("Fix: the *parser* / now") == "Fix the parser  now.md")
        #expect(ChatConversationMoves.exportFileName("???") == "chat.md")
        #expect(ChatConversationMoves.exportFileName(String(repeating: "a", count: 80)).count == 63)
        #expect(ChatConversationMoves.exportFileName("Ação rápida") == "Ação rápida.md")
    }

    @Test func historyListsTheProjectConversationsNotShownElsewhereNewestFirst() {
        let entries = [
            entry("old", project: "p1", updated: 1, count: 2),
            entry("new", project: "p1", updated: 5, count: 1),
            entry("empty", project: "p1", updated: 9, count: 0),
            entry("other", project: "p2", updated: 7, count: 3),
            entry("beside", project: "p1", updated: 8, count: 3),
        ]
        let listed = ChatConversationMoves.history(entries, projectId: "p1", query: "", shownElsewhere: ["beside"])
        #expect(listed.map(\.id) == ["new", "old"])
        let found = ChatConversationMoves.history(entries, projectId: nil, query: " OTH ", shownElsewhere: [])
        #expect(found.map(\.id) == ["other"])
    }

    private func entry(_ id: String, project: String, updated: Double, count: Int) -> ChatIndexEntry {
        var conversation = ChatConversation(id: id, agent: .claude, title: "\(id) chat", cwd: "/repo",
                                            model: "opus", createdAt: 0)
        conversation.projectId = project
        conversation.updatedAt = updated
        return ChatIndexEntry(conversation: conversation, messageCount: count)
    }
}
