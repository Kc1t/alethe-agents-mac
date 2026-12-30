import AletheFoundation
import Foundation

extension ChatSession {
    @discardableResult
    public func send(_ text: String, attachments: [ChatAttachment] = []) async -> Bool {
        let prompt = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, !state.live.busy, !isInTerminal else { return false }
        error = nil
        if ChatShell.isShellInput(prompt) {
            await runShell(prompt)
            return true
        }
        state.conversation.beginTurn(prompt: prompt, attachments: attachments, at: environment.now())
        state.live = ChatLive(busy: true)
        publish()
        do {
            try await ensureProcess()
            try await deliver(outgoing(prompt), attachments: attachments)
            state.conversation.handoff?.delivered = true
        } catch {
            fail(error)
        }
        return true
    }

    public func interrupt() async {
        if cancelShell() { return }
        guard state.live.busy else { return }
        guard !heldForSteering else {
            releaseHeldTurn()
            return
        }
        guard !starting else {
            await stop()
            return
        }
        do {
            try sendInterrupt()
        } catch {
            let running = process
            detach()
            await running?.stop()
            ChatTurns.applyProcessExit(&state, code: nil, at: environment.now())
            publish()
        }
    }

    public func answer(_ requestId: JSONValue, with answer: ChatApprovalAnswer) {
        guard let approval = approvals.first(where: { $0.requestId == requestId }) else { return }
        dropApproval(requestId)
        guard approval.agent == .claude else {
            try? write(CodexChatRequests.reply(to: approval, with: answer))
            return
        }
        if let mode = answer.mode, answer.decision != .deny {
            state.conversation.permissionMode = mode
            runningKey?.permissionMode = mode
            publish()
        }
        try? write(ClaudeChatReplies.reply(to: approval, with: answer))
    }

    public func setPermissionMode(_ mode: ChatPermissionMode) {
        state.conversation.permissionMode = mode
        publish()
        for approval in ChatApprovals.skipped(by: mode, approvals) {
            answer(approval.requestId, with: ChatApprovalAnswer(decision: .allow))
        }
        guard ChatApprovals.switchesLive(mode), process != nil, state.conversation.agent == .claude else { return }
        do {
            try write(ClaudeChatReplies.setMode(nextControlId("mode"), mode))
            runningKey?.permissionMode = mode
        } catch {
            return
        }
    }

    func failTurn(_ reason: String) {
        state.live.stderr = reason
        ChatTurns.applyProcessExit(&state, code: nil, at: environment.now())
        publish()
    }

    private func fail(_ failure: any Error) {
        let message = String(describing: failure)
        guard message != ChatSessionError.cancelled.description else { return }
        error = message
        failTurn(message)
    }

    private func outgoing(_ prompt: String) -> String {
        let asked = shellContext(for: prompt)
        guard let handoff = state.conversation.handoff, handoff.delivered != true else { return asked }
        return "\(handoff.context)\n\n---\n\n\(asked)"
    }

    private func deliver(_ prompt: String, attachments: [ChatAttachment]) async throws {
        guard state.conversation.agent == .codex else {
            let content = ChatTurnInput.claudeContent(prompt, attachments: attachments, limit: environment.imageLimit)
            try write(ClaudeChatReplies.userTurn(content))
            return
        }
        let threadId = try await codexThread()
        let input = ChatTurnInput.codexInput(prompt, attachments: attachments, skills: await skills(for: prompt))
        try write(CodexChatThread.turn(codex.takeRequest(), threadId: threadId, input: input,
                                       conversation: state.conversation))
    }

    func skills(for prompt: String) async -> [ChatSkill] {
        prompt.contains("$") ? await environment.skills() : []
    }

    private func sendInterrupt() throws {
        guard state.conversation.agent == .codex else {
            state.live.interrupting = true
            publish()
            try write(ClaudeChatReplies.interrupt(nextControlId("interrupt")))
            return
        }
        guard let threadId = codex.threadId, let turnId = state.live.turnId else {
            throw ChatSessionError("no turn to interrupt")
        }
        try write(CodexChatThread.interrupt(codex.takeRequest(), threadId: threadId, turnId: turnId))
    }
}
