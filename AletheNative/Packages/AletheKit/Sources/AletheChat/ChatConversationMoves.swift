import Foundation

public enum ChatConversationMoves {
    public static let historyLimit = 40
    static let exportNameLength = 60

    public static func continuation(of source: ChatConversation, id: String, agent: ChatAgent,
                                    agentLabel: String, now: Double) -> ChatConversation {
        var moved = ChatConversation(id: id, agent: agent, title: source.title, cwd: source.cwd,
                                     model: defaultModel(for: agent), permissionMode: source.permissionMode,
                                     createdAt: now)
        moved.projectId = source.projectId
        moved.handoff = ChatHandoff(fromId: source.id, fromAgent: source.agent, fromTitle: source.title,
                                    context: ChatFormat.handoffContext(source, agent: agentLabel))
        return moved
    }

    public static func otherAgent(than agent: ChatAgent) -> ChatAgent {
        agent == .codex ? .claude : .codex
    }

    public static func defaultModel(for agent: ChatAgent) -> String {
        agent == .claude ? "opus" : ""
    }

    public static func renamed(_ title: String) -> String? {
        let next = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return next.isEmpty ? nil : next
    }

    public static func exportFileName(_ title: String) -> String {
        let kept = title.unicodeScalars.filter { scalar in
            CharacterSet.alphanumerics.contains(scalar) || " _-".unicodeScalars.contains(scalar)
        }
        let cleaned = String(kept).trimmingCharacters(in: .whitespaces)
        let name = String(cleaned.prefix(exportNameLength))
        return (name.isEmpty ? "chat" : name) + ".md"
    }

    public static func history(_ entries: [ChatIndexEntry], projectId: String?, query: String,
                               shownElsewhere: Set<String>) -> [ChatConversation] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let shown = entries
            .filter { entry in (entry.messageCount ?? 0) > 0 || !entry.conversation.messages.isEmpty }
            .map(\.conversation)
            .filter { conversation in
                !shownElsewhere.contains(conversation.id)
                    && (projectId == nil || conversation.projectId == projectId)
                    && (needle.isEmpty || conversation.title.lowercased().contains(needle))
            }
            .sorted { $0.updatedAt > $1.updatedAt }
        return Array(shown.prefix(historyLimit))
    }
}
