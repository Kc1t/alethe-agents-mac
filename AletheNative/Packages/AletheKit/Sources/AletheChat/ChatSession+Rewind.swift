import AletheFoundation
import Foundation

public enum ChatRewind {
    public static func allows(_ conversation: ChatConversation, at messageId: String, busy: Bool) -> Bool {
        guard !busy, let index = conversation.messages.firstIndex(where: { $0.id == messageId }),
              case .user(let target) = conversation.messages[index], target.shell == nil else { return false }
        if conversation.agent == .codex { return target.turnId?.isEmpty == false }
        guard let previous = agentMessage(before: index, in: conversation.messages) else { return true }
        guard case .assistant(let reply) = previous else { return false }
        return reply.lastUuid?.isEmpty == false && conversation.sessionId?.isEmpty == false
    }

    public static func lastPrompt(_ conversation: ChatConversation) -> ChatUserMessage? {
        for message in conversation.messages.reversed() {
            if case .user(let prompt) = message { return prompt }
        }
        return nil
    }

    private static func agentMessage(before index: Int, in messages: [ChatMessage]) -> ChatMessage? {
        messages[..<index].last { message in
            guard case .user(let prompt) = message else { return true }
            return prompt.shell == nil
        }
    }
}

extension ChatSession {
    public func rewind(to messageId: String) async throws -> String? {
        let conversation = state.conversation
        guard !state.live.busy, !isInTerminal,
              let index = conversation.messages.firstIndex(where: { $0.id == messageId }),
              case .user(let target) = conversation.messages[index] else { return nil }
        let kept = Array(conversation.messages[..<index])
        if conversation.agent == .codex {
            guard let turnId = target.turnId, !turnId.isEmpty else { return nil }
            try await ask { CodexChatThread.revert($0, threadId: $1, beforeTurnId: turnId) }
        } else {
            guard await rewindClaude(keeping: kept) else { return nil }
        }
        state.conversation.messages = kept
        state.conversation.context = nil
        state.conversation.updatedAt = environment.now()
        state.live = .idle
        approvals = []
        publish()
        return target.text
    }

    public func compact() async throws {
        guard state.conversation.agent == .codex, !state.live.busy, !isInTerminal else { return }
        try await ask { CodexChatThread.compact($0, threadId: $1) }
    }

    func requestAnswered(_ message: JSONObject) -> Bool {
        guard message["method"] == nil, let request = message["id"]?.intValue,
              let waiting = codex.replies.removeValue(forKey: request) else { return false }
        guard let failure = message["error"]?.objectValue else {
            waiting.resume()
            return true
        }
        waiting.resume(throwing: ChatSessionError(failure["message"]?.stringValue ?? "failed"))
        return true
    }

    private func rewindClaude(keeping kept: [ChatMessage]) async -> Bool {
        var previous: ChatAssistantMessage?
        for case .assistant(let reply) in kept { previous = reply }
        guard previous == nil || previous?.lastUuid?.isEmpty == false else { return false }
        let running = process
        if running != nil { detach() }
        await running?.stop()
        if previous == nil { state.conversation.sessionId = nil }
        state.conversation.resumeAt = previous?.lastUuid
        return true
    }

    private func ask(_ request: (Int, String) -> JSONObject) async throws {
        if process == nil || codex.threadId == nil { try await ensureProcess() }
        let threadId = try await codexThread()
        let number = codex.takeRequest()
        let message = request(number, threadId)
        try await withCheckedThrowingContinuation { (reply: CheckedContinuation<Void, any Error>) in
            do {
                try write(message)
                codex.replies[number] = reply
            } catch {
                reply.resume(throwing: error)
            }
        }
    }
}
