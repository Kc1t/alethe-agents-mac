import AletheFoundation

public enum CodexChatRequest: Hashable, Sendable {
    case ask(ChatApproval)
    case reply(JSONObject)
}

public struct ChatApprovalAnswer: Hashable, Sendable {
    public enum Decision: String, Hashable, Sendable {
        case allow, allowSession, deny
    }

    public var decision: Decision
    public var message: String?
    public var answers: [String: [String]]
    public var mode: ChatPermissionMode?

    public init(decision: Decision, message: String? = nil, answers: [String: [String]] = [:],
                mode: ChatPermissionMode? = nil) {
        self.decision = decision
        self.message = message
        self.answers = answers
        self.mode = mode
    }
}

public enum CodexChatRequests {
    static let unsupportedCode = -32_601
    private static let approvable: Set<String> = [
        "item/commandExecution/requestApproval", "item/fileChange/requestApproval",
    ]
    private static let decisions: [ChatApprovalAnswer.Decision: String] = [
        .allow: "accept", .allowSession: "acceptForSession", .deny: "decline",
    ]

    public static func handle(_ message: JSONObject, mode: ChatPermissionMode?, at now: Double) -> CodexChatRequest? {
        guard let id = message["id"], let method = message["method"]?.nonEmptyString else { return nil }
        let params = message["params"]?.objectValue ?? [:]
        if method == "item/tool/requestUserInput" {
            let questions = ChatApprovals.codexQuestions(params)
            var approval = ChatApproval(requestId: id, agent: .codex, tool: ChatApprovals.questionTool,
                                        detail: questions.map(\.question).joined(separator: "\n"), input: params)
            approval.questions = questions
            approval.at = now
            return .ask(approval)
        }
        guard approvable.contains(method) else {
            return .reply(error(id, "\(method) is not supported in Alethe chat"))
        }
        guard mode == .standard else { return .reply(decision(id, mode == .bypassPermissions ? "accept" : "decline")) }
        let command = CodexChatStream.commandText(params["command"])
        let detail = [command, ChatApprovals.text(params["reason"]), ChatApprovals.text(params["grantRoot"])]
            .first { !$0.isEmpty } ?? method
        let tool = method.contains("commandExecution") ? "Bash" : "Edit"
        var approval = ChatApproval(requestId: id, agent: .codex, tool: tool, detail: detail, input: params)
        approval.at = now
        return .ask(approval)
    }

    public static func reply(to approval: ChatApproval, with answer: ChatApprovalAnswer) -> JSONObject {
        guard approval.questions != nil else {
            return decision(approval.requestId, decisions[answer.decision] ?? "decline")
        }
        let answers: JSONObject = answer.decision == .deny ? [:] : answer.answers.mapValues { values in
            .object(["answers": .array(values.map(JSONValue.string))])
        }
        return ["id": approval.requestId, "result": .object(["answers": .object(answers)])]
    }

    private static func decision(_ id: JSONValue, _ decision: String) -> JSONObject {
        ["id": id, "result": .object(["decision": .string(decision)])]
    }

    private static func error(_ id: JSONValue, _ message: String) -> JSONObject {
        ["id": id, "error": .object(["code": .number(Double(unsupportedCode)), "message": .string(message)])]
    }
}
