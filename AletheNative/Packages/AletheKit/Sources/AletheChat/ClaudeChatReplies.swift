import AletheFoundation

enum ClaudeChatReplies {
    static let declined = "The user declined this action."

    static func userTurn(_ content: [JSONValue]) -> JSONObject {
        ["type": .string("user"), "message": .object(["role": .string("user"), "content": .array(content)])]
    }

    static func control(_ requestId: String, _ request: JSONObject) -> JSONObject {
        ["type": .string("control_request"), "request_id": .string(requestId), "request": .object(request)]
    }

    static func interrupt(_ requestId: String) -> JSONObject {
        control(requestId, ["subtype": .string("interrupt")])
    }

    static func setMode(_ requestId: String, _ mode: ChatPermissionMode) -> JSONObject {
        control(requestId, ["subtype": .string("set_permission_mode"), "mode": .string(mode.rawValue)])
    }

    static func allow(_ requestId: JSONValue, input: JSONObject) -> JSONObject {
        response(requestId, ["behavior": .string("allow"), "updatedInput": .object(input)])
    }

    static func reply(to approval: ChatApproval, with answer: ChatApprovalAnswer) -> JSONObject {
        guard answer.decision != .deny else {
            let typed = answer.message?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let message = typed.isEmpty ? declined : typed
            return response(approval.requestId, ["behavior": .string("deny"), "message": .string(message)])
        }
        var body: JSONObject = ["behavior": .string("allow"), "updatedInput": .object(updatedInput(approval, answer))]
        if let permissions = updatedPermissions(approval, answer) { body["updatedPermissions"] = .array(permissions) }
        return response(approval.requestId, body)
    }

    private static func updatedInput(_ approval: ChatApproval, _ answer: ChatApprovalAnswer) -> JSONObject {
        guard approval.questions != nil else { return approval.input }
        var input = approval.input
        input["answers"] = .object(answer.answers.mapValues { .string($0.joined(separator: ", ")) })
        return input
    }

    private static func updatedPermissions(_ approval: ChatApproval, _ answer: ChatApprovalAnswer) -> [JSONValue]? {
        if let mode = answer.mode {
            let change: JSONObject = [
                "type": .string("setMode"), "mode": .string(mode.rawValue), "destination": .string("session"),
            ]
            return [.object(change)]
        }
        return answer.decision == .allowSession ? approval.suggestions : nil
    }

    private static func response(_ requestId: JSONValue, _ body: JSONObject) -> JSONObject {
        let inner: JSONObject = ["subtype": .string("success"), "request_id": requestId, "response": .object(body)]
        return ["type": .string("control_response"), "response": .object(inner)]
    }
}
