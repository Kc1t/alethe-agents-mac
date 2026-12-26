import AletheFoundation
import Foundation

public enum ChatQueue {
    public static let shellPrefix = "!"
    private static let slashPrefix = "/"

    public static func joinsRunningTurn(_ text: String) -> Bool {
        !leading(text).hasPrefix(slashPrefix) && !isShellInput(text)
    }

    public static func isShellInput(_ text: String) -> Bool {
        let trimmed = leading(text)
        guard trimmed.hasPrefix(shellPrefix) else { return false }
        return !trimmed.dropFirst(shellPrefix.count).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public static func canSendNow(_ text: String, in snapshot: ChatSessionSnapshot) -> Bool {
        guard snapshot.live.busy else { return true }
        guard snapshot.isRunning, !snapshot.live.interrupting, !runsShell(snapshot.conversation),
              joinsRunningTurn(text) else { return false }
        guard snapshot.conversation.agent == .codex else { return true }
        return snapshot.live.turnId != nil && snapshot.conversation.sessionId != nil
    }

    public static func lastTurnStopped(_ conversation: ChatConversation) -> Bool {
        guard let last = conversation.messages.last else { return false }
        if case .assistant(let reply) = last { return reply.interrupted == true }
        guard case .user(let prompt) = last else { return false }
        return prompt.shell?.status == .cancelled
    }

    static func runsShell(_ conversation: ChatConversation) -> Bool {
        guard case .user(let prompt) = conversation.messages.last else { return false }
        return prompt.shell?.status == .running
    }

    private static func leading(_ text: String) -> Substring {
        text.drop(while: \.isWhitespace)
    }
}

extension ChatConversation {
    public mutating func interject(_ message: ChatUserMessage) {
        let now = message.at
        if let index = openAssistantIndex, let open = openAssistant, open.blocks.isEmpty {
            messages.remove(at: index)
        } else {
            closeOpenTurn(at: now)
        }
        updatedAt = now
        var reply = ChatAssistantMessage(id: "a-\(message.id)", startedAt: now)
        reply.model = resolvedModel
        messages += [.user(message), .assistant(reply)]
    }
}

extension ClaudeChatReplies {
    static func steer(_ content: [JSONValue], uuid: String) -> JSONObject {
        var message = userTurn(content)
        message["uuid"] = .string(uuid)
        message["priority"] = .string("now")
        return message
    }

    static func backgroundTasks(_ requestId: String) -> JSONObject {
        control(requestId, ["subtype": .string("background_tasks")])
    }
}

extension CodexChatThread {
    static func steer(_ id: Int, threadId: String, input: [JSONValue], turnId: String) -> JSONObject {
        let params: JSONObject = [
            "threadId": .string(threadId), "input": .array(input), "expectedTurnId": .string(turnId),
        ]
        return ["id": .number(Double(id)), "method": .string("turn/steer"), "params": .object(params)]
    }
}
