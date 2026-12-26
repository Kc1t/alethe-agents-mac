import Foundation

extension ChatSession {
    @discardableResult
    public func release() async -> Bool {
        guard state.conversation.openedInTerminalAt == nil else { return false }
        let now = environment.now()
        state.conversation.openedInTerminalAt = now
        let running = process
        if starting { cancelStart() }
        detach(.cancelled)
        approvals = []
        ChatTurns.applyProcessExit(&state, code: nil, at: now)
        publish()
        await running?.stop()
        return true
    }

    public func reclaim() {
        guard state.conversation.openedInTerminalAt != nil else { return }
        state.conversation.openedInTerminalAt = nil
        publish()
    }

    public func rename(_ title: String) {
        guard let next = ChatConversationMoves.renamed(title) else { return }
        state.conversation.title = next
        state.conversation.untitled = nil
        publish()
    }

    var isInTerminal: Bool { state.conversation.openedInTerminalAt != nil }
}
