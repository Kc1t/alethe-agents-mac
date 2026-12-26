public struct ChatContextUsage: Codable, Hashable, Sendable {
    public var used: Double
    public var window: Double?

    public init(used: Double, window: Double? = nil) {
        self.used = used
        self.window = window
    }
}

public struct ChatHandoff: Codable, Hashable, Sendable {
    public var fromId: String
    public var fromAgent: ChatAgent
    public var fromTitle: String
    public var context: String
    public var delivered: Bool?

    public init(fromId: String, fromAgent: ChatAgent, fromTitle: String, context: String) {
        self.fromId = fromId
        self.fromAgent = fromAgent
        self.fromTitle = fromTitle
        self.context = context
    }
}
