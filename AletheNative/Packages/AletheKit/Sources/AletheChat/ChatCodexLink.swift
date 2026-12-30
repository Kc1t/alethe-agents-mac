struct ChatProcessKey: Hashable, Sendable {
    var model: String
    var permissionMode: ChatPermissionMode
    var effort: String

    init(_ conversation: ChatConversation) {
        model = conversation.model
        permissionMode = conversation.permissionMode
        effort = conversation.agent == .codex ? "" : conversation.effort ?? ""
    }
}

struct ChatCodexLink {
    static let firstTurnRequest = 10

    var threadId: String?
    var nextRequest = Self.firstTurnRequest
    var threadWaiters: [CheckedContinuation<String, any Error>] = []
    var replies: [Int: CheckedContinuation<Void, any Error>] = [:]

    mutating func takeRequest() -> Int {
        nextRequest += 1
        return nextRequest
    }

    func fail(_ error: ChatSessionError) {
        threadWaiters.forEach { $0.resume(throwing: error) }
        replies.values.forEach { $0.resume(throwing: error) }
    }
}
