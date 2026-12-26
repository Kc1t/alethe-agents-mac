public struct ChatRetry: Hashable, Sendable {
    public var attempt: Double
    public var max: Double?

    public init(attempt: Double, max: Double? = nil) {
        self.attempt = attempt
        self.max = max
    }
}

public struct ChatToolJSON: Hashable, Sendable {
    public var id: String
    public var json: String

    public init(id: String, json: String = "") {
        self.id = id
        self.json = json
    }
}

public struct ChatLive: Hashable, Sendable {
    public static let idle = ChatLive()

    public var busy = false
    public var draft = ""
    public var thinkingSince: Double?
    public var stderr: String?
    public var turnId: String?
    public var turnTokens: Double?
    public var thinking: String?
    public var retry: ChatRetry?
    public var interrupting = false
    public var toolJSON: ChatToolJSON?

    public init(busy: Bool = false, stderr: String? = nil) {
        self.busy = busy
        self.stderr = stderr
    }

    public var afterTurn: ChatLive { ChatLive(stderr: stderr) }
}

public struct ChatStreamState: Hashable, Sendable {
    public var conversation: ChatConversation
    public var live: ChatLive

    public init(conversation: ChatConversation, live: ChatLive = .idle) {
        self.conversation = conversation
        self.live = live
    }
}
