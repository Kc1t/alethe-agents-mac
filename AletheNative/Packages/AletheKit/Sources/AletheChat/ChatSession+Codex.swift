import AletheFoundation

extension ChatSession {
    private static let untitledLength = 8

    func openCodexThread() async throws {
        try write(CodexChatThread.initialize())
        try write(CodexChatThread.initialized())
        try write(CodexChatThread.open(state.conversation))
        _ = try await codexThread()
    }

    func codexThread() async throws -> String {
        if let threadId = codex.threadId { return threadId }
        return try await withCheckedThrowingContinuation { codex.threadWaiters.append($0) }
    }

    func receiveCodex(_ message: JSONObject) {
        let requestId = message["id"]
        if steerAnswered(message) || requestAnswered(message) { return }
        if requestId != nil, message["method"]?.nonEmptyString != nil {
            codexRequest(message)
            return
        }
        if requestId?.intValue == CodexChatThread.openRequest {
            threadOpened(message)
            return
        }
        if requestId?.intValue != nil, let failure = message["error"]?.objectValue {
            failTurn(failure["message"]?.stringValue ?? "codex refused the turn")
            return
        }
        CodexChatStream.apply(message, to: &state, at: environment.now())
        if ChatStreamDelta.isDelta(message, agent: .codex) || message["type"]?.stringValue == "stderr" {
            publishSoon()
        } else {
            publish()
        }
    }

    private func codexRequest(_ message: JSONObject) {
        let request = CodexChatRequests.handle(message, mode: state.conversation.permissionMode, at: environment.now())
        if case .ask(let approval) = request { addApproval(approval) }
        if case .reply(let reply) = request { try? write(reply) }
    }

    private func threadOpened(_ message: JSONObject) {
        if let failure = message["error"]?.objectValue {
            failThread(failure["message"]?.stringValue ?? "codex did not open the thread")
            return
        }
        let result = message["result"]?.objectValue ?? [:]
        let thread = result["thread"]?.objectValue ?? [:]
        guard let threadId = thread["id"]?.nonEmptyString else {
            failThread("codex did not return a thread")
            return
        }
        codex.threadId = threadId
        let waiters = codex.threadWaiters
        codex.threadWaiters = []
        resumeThread(threadId, thread: thread, model: result["model"]?.stringValue)
        waiters.forEach { $0.resume(returning: threadId) }
        publish()
    }

    private func failThread(_ reason: String) {
        let waiters = codex.threadWaiters
        codex.threadWaiters = []
        waiters.forEach { $0.resume(throwing: ChatSessionError(reason)) }
    }

    private func resumeThread(_ threadId: String, thread: JSONObject, model: String?) {
        var conversation = state.conversation
        let untitled = conversation.title == conversation.sessionId.map { String($0.prefix(Self.untitledLength)) }
        conversation.sessionId = threadId
        conversation.resolvedModel = model ?? conversation.resolvedModel
        let turns = thread["turns"]?.arrayValue ?? []
        guard conversation.messages.isEmpty, !turns.isEmpty else {
            state.conversation = conversation
            return
        }
        var history = CodexChatHistory.fromTurns(conversation, turns: turns)
        let prompt = history.messages.lazy.compactMap(Self.userText).first
        if untitled, let title = thread["name"]?.nonEmptyString ?? prompt.map(ChatFormat.titleFromPrompt) {
            history.title = title
        }
        state.conversation = history
    }

    private static func userText(_ message: ChatMessage) -> String? {
        guard case .user(let user) = message else { return nil }
        return user.text
    }
}
