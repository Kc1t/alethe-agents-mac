public struct ChatSessionSnapshot: Hashable, Sendable {
    public var conversation: ChatConversation
    public var live: ChatLive
    public var approvals: [ChatApproval]
    public var error: String?
    public var isRunning: Bool
    public var queued: [ChatQueuedMessage] = []
    public var steering: Set<String> = []

    public init(conversation: ChatConversation, live: ChatLive, approvals: [ChatApproval] = [],
                error: String? = nil, isRunning: Bool = false) {
        self.conversation = conversation
        self.live = live
        self.approvals = approvals
        self.error = error
        self.isRunning = isRunning
    }
}
