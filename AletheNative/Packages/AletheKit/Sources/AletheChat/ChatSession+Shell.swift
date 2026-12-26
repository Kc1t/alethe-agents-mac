import AletheFoundation
import Foundation

extension ChatSession {
    nonisolated public func program(for agent: ChatAgent) -> ChatProgram? {
        environment.program(agent)
    }

    func runShell(_ input: String) async {
        let now = environment.now()
        var message = ChatUserMessage(id: "sh-\(ChatNumber.text(now))",
                                      text: input.trimmingCharacters(in: .whitespacesAndNewlines), at: now)
        message.shell = ChatShellRun(status: .running)
        state.conversation.messages.append(.user(message))
        state.conversation.updatedAt = now
        state.live = ChatLive(busy: true)
        runningShell = true
        publish()
        let run = await shellRun(ChatShell.command(of: input))
        settleShell(message.id, run)
    }

    func cancelShell() -> Bool {
        guard let shellJob else { return false }
        shellJob.cancel()
        return true
    }

    func settleExit(code: Int32?) {
        guard !runningShell else { return }
        ChatTurns.applyProcessExit(&state, code: code, at: environment.now())
    }

    func shellContext(for prompt: String) -> String {
        let asked = state.conversation.messages.last { $0.role == "user" }?.id
        return ChatShell.withContext(prompt, runs: ChatShell.runsBefore(state.conversation.messages, beforeId: asked))
    }

    private func shellRun(_ command: String) async -> ChatShellRun {
        guard let shell = await environment.shell() else { return Self.failedRun("shell_failed: no shell") }
        do {
            let job = try ChatShellJob.start(command, in: state.conversation.cwd, shell: shell,
                                             timeout: environment.shellTimeout)
            shellJob = job
            let result = await job.result()
            if shellJob === job { shellJob = nil }
            return ChatShell.run(of: result)
        } catch {
            return Self.failedRun(error.description)
        }
    }

    private func settleShell(_ messageId: String, _ run: ChatShellRun) {
        let messages = state.conversation.messages
        if let index = messages.firstIndex(where: { $0.id == messageId }), case .user(var user) = messages[index] {
            user.shell = run
            state.conversation.messages[index] = .user(user)
        }
        state.conversation.updatedAt = environment.now()
        runningShell = false
        if !Self.hasOpenReply(state.conversation.messages) { state.live.busy = false }
        publish()
        if !state.live.busy { turnEnded() }
    }

    private static func hasOpenReply(_ messages: [ChatMessage]) -> Bool {
        guard case .assistant(let reply) = messages.last else { return false }
        return reply.endedAt == nil
    }

    private static func failedRun(_ error: String) -> ChatShellRun {
        var run = ChatShellRun(status: .failed)
        run.error = error
        return run
    }
}
