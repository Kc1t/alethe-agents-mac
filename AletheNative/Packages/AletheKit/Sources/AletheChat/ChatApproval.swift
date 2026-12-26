import AletheFoundation

public struct ChatQuestionOption: Codable, Hashable, Sendable {
    public var label: String
    public var description: String

    public init(label: String, description: String) {
        self.label = label
        self.description = description
    }
}

public struct ChatQuestion: Codable, Hashable, Sendable {
    public var id: String
    public var header: String
    public var question: String
    public var options: [ChatQuestionOption]
    public var multiSelect: Bool
    public var allowOther: Bool

    public init(id: String, header: String, question: String, options: [ChatQuestionOption],
                multiSelect: Bool, allowOther: Bool) {
        self.id = id
        self.header = header
        self.question = question
        self.options = options
        self.multiSelect = multiSelect
        self.allowOther = allowOther
    }
}

public struct ChatApproval: Codable, Hashable, Sendable {
    public var requestId: JSONValue
    public var agent: ChatAgent
    public var tool: String
    public var detail: String
    public var input: JSONObject
    public var suggestions: [JSONValue]?
    public var questions: [ChatQuestion]?
    public var at: Double?

    public init(requestId: JSONValue, agent: ChatAgent, tool: String, detail: String, input: JSONObject = [:]) {
        self.requestId = requestId
        self.agent = agent
        self.tool = tool
        self.detail = detail
        self.input = input
    }
}
