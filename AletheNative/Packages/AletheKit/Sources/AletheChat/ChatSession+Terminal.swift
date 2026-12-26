import Foundation

extension ChatSession {
    public func release() async {
        let running = process
        if starting { cancelStart() }
        detach(.cancelled)
        await running?.stop()
        approvals = []
        state.live = ChatLive(stderr: state.live.stderr)
        state.conversation.openedInTerminalAt = environment.now()
        publish()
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
