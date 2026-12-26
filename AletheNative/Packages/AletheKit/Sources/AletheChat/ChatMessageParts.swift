public struct ChatAttachment: Codable, Hashable, Sendable {
    public var path: String
    public var name: String
    public var size: Double
    public var image: Bool

    public init(path: String, name: String, size: Double, image: Bool) {
        self.path = path
        self.name = name
        self.size = size
        self.image = image
    }
}

public struct ChatShellRun: Codable, Hashable, Sendable {
    public var status: ChatShellStatus
    public var exitCode: Int?
    public var output: String?
    public var truncated: Bool?
    public var durationMs: Double?
    public var error: String?

    public init(status: ChatShellStatus) {
        self.status = status
    }
}

public struct ChatUserMessage: Codable, Hashable, Sendable {
    public var id: String
    public var text: String
    public var at: Double
    public var attachments: [ChatAttachment]?
    public var turnId: String?
    public var shell: ChatShellRun?

    public init(id: String, text: String, at: Double, attachments: [ChatAttachment]? = nil) {
        self.id = id
        self.text = text
        self.at = at
        self.attachments = attachments
    }
}

public struct ChatAssistantMessage: Codable, Hashable, Sendable {
    public var id: String
    public var blocks: [ChatBlock]
    public var model: String?
    public var startedAt: Double
    public var endedAt: Double?
    public var durationMs: Double?
    public var tokens: Double?
    public var costUsd: Double?
    public var error: String?
    public var interrupted: Bool?
    public var lastUuid: String?

    public init(id: String, blocks: [ChatBlock] = [], startedAt: Double) {
        self.id = id
        self.blocks = blocks
        self.startedAt = startedAt
    }
}
