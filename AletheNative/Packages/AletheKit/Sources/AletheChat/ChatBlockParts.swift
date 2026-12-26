import AletheFoundation

public struct ChatTextBlock: Codable, Hashable, Sendable {
    public var text: String

    public init(text: String) {
        self.text = text
    }
}

public struct ChatThinkingBlock: Codable, Hashable, Sendable {
    public var text: String
    public var durationMs: Double?

    public init(text: String, durationMs: Double? = nil) {
        self.text = text
        self.durationMs = durationMs
    }
}

public struct ChatDiffHunk: Codable, Hashable, Sendable {
    public var oldStart: Int
    public var newStart: Int
    public var lines: [String]

    public init(oldStart: Int, newStart: Int, lines: [String]) {
        self.oldStart = oldStart
        self.newStart = newStart
        self.lines = lines
    }
}

public struct ChatFileDiff: Codable, Hashable, Sendable {
    public var path: String
    public var hunks: [ChatDiffHunk]

    public init(path: String, hunks: [ChatDiffHunk]) {
        self.path = path
        self.hunks = hunks
    }
}

public struct ChatToolTask: Codable, Hashable, Sendable {
    public var status: ChatTaskStatus
    public var progress: String?

    public init(status: ChatTaskStatus, progress: String? = nil) {
        self.status = status
        self.progress = progress
    }
}

public struct ChatToolBlock: Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var input: JSONObject
    public var result: String?
    public var isError: Bool?
    public var exitCode: Int?
    public var diffs: [ChatFileDiff]?
    public var children: [ChatBlock]?
    public var task: ChatToolTask?
    public var startedAt: Double
    public var endedAt: Double?

    public init(id: String, name: String, input: JSONObject = [:], startedAt: Double) {
        self.id = id
        self.name = name
        self.input = input
        self.startedAt = startedAt
    }
}

public struct ChatPlanStep: Codable, Hashable, Sendable {
    public var text: String
    public var status: ChatPlanStepStatus

    public init(text: String, status: ChatPlanStepStatus) {
        self.text = text
        self.status = status
    }
}

public struct ChatPlanBlock: Codable, Hashable, Sendable {
    public var steps: [ChatPlanStep]
    public var explanation: String?

    public init(steps: [ChatPlanStep], explanation: String? = nil) {
        self.steps = steps
        self.explanation = explanation
    }
}

public struct ChatNoticeBlock: Codable, Hashable, Sendable {
    public var notice: String
    public var tokens: Double?

    public init(notice: String, tokens: Double? = nil) {
        self.notice = notice
        self.tokens = tokens
    }
}
