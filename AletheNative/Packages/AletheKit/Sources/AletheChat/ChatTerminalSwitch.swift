import AletheFoundation
import Foundation

public struct ChatSessionImport: Hashable, Sendable {
    public var agent: ChatAgent
    public var cwd: String
    public var projectId: String?
    public var sessionId: String
    public var title: String?

    public init(agent: ChatAgent, cwd: String, projectId: String?, sessionId: String, title: String? = nil) {
        self.agent = agent
        self.cwd = cwd
        self.projectId = projectId
        self.sessionId = sessionId
        self.title = title
    }
}

public enum ChatSwitchLock: Sendable {
    case reclaim
    case keepLocked
}

public struct ChatSwitchOutcome: Hashable, Sendable {
    public var conversationId: String
    public var closesPane: Bool

    public init(conversationId: String, closesPane: Bool) {
        self.conversationId = conversationId
        self.closesPane = closesPane
    }
}

public enum ChatTerminalSwitch {
    public static let terminalNameLength = 32
    static let sessionTitleLength = 8

    public static func session(agent: String, sessionId: String?, cwd: String, projectId: String?,
                               title: String?) -> ChatSessionImport? {
        let chatAgent = ChatAgent(rawValue: agent)
        guard chatAgent == .claude || chatAgent == .codex,
              let sessionId = sessionId?.trimmingCharacters(in: .whitespacesAndNewlines), !sessionId.isEmpty
        else { return nil }
        return ChatSessionImport(agent: chatAgent, cwd: cwd, projectId: projectId, sessionId: sessionId, title: title)
    }

    public static func canSwitch(tabCount: Int, session: ChatSessionImport?) -> Bool {
        tabCount == 1 && session != nil
    }

    public static func existing(_ session: ChatSessionImport, in conversations: [ChatConversation]) -> String? {
        conversations.first { $0.sessionId == session.sessionId }?.id
    }

    public static func conversation(_ session: ChatSessionImport, id: String, permissionMode: ChatPermissionMode,
                                    now: Double, transcript: [JSONObject] = []) -> ChatConversation {
        let named = session.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let title = named.isEmpty ? String(session.sessionId.prefix(sessionTitleLength)) : named
        var conversation = ChatConversation(id: id, agent: session.agent, title: title, cwd: session.cwd,
                                            model: session.agent == .claude ? "opus" : "",
                                            permissionMode: permissionMode, createdAt: now)
        conversation.projectId = session.projectId
        conversation.sessionId = session.sessionId
        guard session.agent == .claude, !transcript.isEmpty else { return conversation }
        conversation = ChatTurns.fromClaudeTranscript(conversation, entries: transcript)
        guard named.isEmpty, let prompt = firstPrompt(conversation) else { return conversation }
        conversation.title = ChatFormat.titleFromPrompt(prompt)
        return conversation
    }

    public static func terminalTitle(_ conversation: ChatConversation) -> String {
        String(conversation.title.prefix(terminalNameLength))
    }

    public static func canOpenInTerminal(_ conversation: ChatConversation, busy: Bool) -> Bool {
        conversation.sessionId?.isEmpty == false && conversation.projectId?.isEmpty == false && !busy
            && conversation.openedInTerminalAt == nil
    }

    public static func outcome(found: String, pending: String, shownElsewhere: Set<String>) -> ChatSwitchOutcome {
        ChatSwitchOutcome(conversationId: found, closesPane: found != pending && shownElsewhere.contains(found))
    }

    public static func isHeld(_ sessionId: String?, byTerminals sessions: [String?]) -> Bool {
        guard let sessionId, !sessionId.isEmpty else { return false }
        return sessions.contains(sessionId)
    }

    private static func firstPrompt(_ conversation: ChatConversation) -> String? {
        conversation.messages.lazy.compactMap { message -> String? in
            guard case .user(let prompt) = message else { return nil }
            return prompt.text
        }.first
    }
}
