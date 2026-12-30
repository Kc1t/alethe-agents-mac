import AletheFoundation

enum CodexChatThread {
    static let initializeRequest = 1
    static let openRequest = 2
    private static let sandboxes: [ChatPermissionMode: String] = [
        .standard: "workspace-write", .plan: "read-only", .acceptEdits: "workspace-write",
        .bypassPermissions: "danger-full-access",
    ]

    static func approvalPolicy(_ mode: ChatPermissionMode) -> String {
        mode == .standard ? "on-request" : "never"
    }

    static func initialize() -> JSONObject {
        let client: JSONObject = ["name": .string("alethe-chat"), "title": .string("Alethe"), "version": .string("1")]
        let capabilities: JSONObject = ["experimentalApi": .bool(true)]
        let params: JSONObject = ["clientInfo": .object(client), "capabilities": .object(capabilities)]
        return request(initializeRequest, "initialize", params)
    }

    static func initialized() -> JSONObject {
        ["method": .string("initialized")]
    }

    static func open(_ conversation: ChatConversation) -> JSONObject {
        let method = conversation.sessionId == nil ? "thread/start" : "thread/resume"
        return request(openRequest, method, params(conversation))
    }

    static func params(_ conversation: ChatConversation) -> JSONObject {
        let mode = conversation.permissionMode
        var params: JSONObject = [
            "cwd": .string(conversation.cwd), "approvalPolicy": .string(approvalPolicy(mode)),
            "sandbox": .string(sandboxes[mode] ?? "workspace-write"),
        ]
        if !conversation.model.isEmpty { params["model"] = .string(conversation.model) }
        if let sessionId = conversation.sessionId { params["threadId"] = .string(sessionId) }
        return params
    }

    static func turn(_ id: Int, threadId: String, input: [JSONValue], conversation: ChatConversation) -> JSONObject {
        var params: JSONObject = [
            "threadId": .string(threadId), "input": .array(input),
            "approvalPolicy": .string(approvalPolicy(conversation.permissionMode)),
        ]
        if let effort = conversation.effort, !effort.isEmpty { params["effort"] = .string(effort) }
        return request(id, "turn/start", params)
    }

    static func interrupt(_ id: Int, threadId: String, turnId: String) -> JSONObject {
        request(id, "turn/interrupt", ["threadId": .string(threadId), "turnId": .string(turnId)])
    }

    static func revert(_ id: Int, threadId: String, beforeTurnId: String) -> JSONObject {
        request(id, "thread/revert", ["threadId": .string(threadId), "beforeTurnId": .string(beforeTurnId)])
    }

    static func compact(_ id: Int, threadId: String) -> JSONObject {
        request(id, "thread/compact/start", ["threadId": .string(threadId)])
    }

    private static func request(_ id: Int, _ method: String, _ params: JSONObject) -> JSONObject {
        ["id": .number(Double(id)), "method": .string(method), "params": .object(params)]
    }
}
