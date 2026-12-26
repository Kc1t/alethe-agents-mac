public struct ChatSessionError: Error, Hashable, Sendable, CustomStringConvertible {
    public static let cancelled = ChatSessionError("chat start cancelled")
    public static let stopped = ChatSessionError("process stopped")
    public static let notRunning = ChatSessionError("chat_not_running")

    public let description: String

    public init(_ description: String) {
        self.description = description
    }
}
