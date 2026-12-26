import AletheFoundation

extension ChatSession {
    func receiveClaude(_ event: JSONObject) {
        let type = event["type"]?.stringValue
        if type == "control_request" {
            claudeRequest(event)
            return
        }
        if type == "control_response", takeControlReply(event) { return }
        if type == "control_cancel_request" {
            dropApproval(.string(event["request_id"]?.stringValue ?? ""))
            return
        }
        if steerEvent(event) { return }
        if type == "system", event["subtype"]?.stringValue == "commands_changed" { return }
        let goesOn = keepsTurnForSteering(event)
        ClaudeChatStream.apply(event, to: &state, at: environment.now())
        if goesOn { state.live.busy = true }
        let mode = state.conversation.permissionMode
        if type == "system", ChatApprovals.switchesLive(mode) { runningKey?.permissionMode = mode }
        if ChatStreamDelta.isDelta(event, agent: .claude) || type == "stderr" {
            publishSoon()
        } else {
            publish()
        }
    }

    func addApproval(_ approval: ChatApproval) {
        var stamped = approval
        stamped.at = approval.at ?? environment.now()
        approvals.append(stamped)
        publish()
    }

    func dropApproval(_ requestId: JSONValue) {
        approvals.removeAll { $0.requestId == requestId }
        publish()
    }

    private func claudeRequest(_ event: JSONObject) {
        let request = event["request"]?.objectValue ?? [:]
        guard request["subtype"]?.stringValue == "can_use_tool" else { return }
        let requestId = JSONValue.string(event["request_id"]?.stringValue ?? "")
        let input = request["input"]?.objectValue ?? [:]
        let tool = request["tool_name"]?.nonEmptyString ?? "Tool"
        guard !ChatApprovals.skipsApproval(state.conversation.permissionMode, tool: tool) else {
            try? write(ClaudeChatReplies.allow(requestId, input: input))
            return
        }
        let fallback = request["description"]?.nonEmptyString ?? tool
        var approval = ChatApproval(requestId: requestId, agent: .claude, tool: tool,
                                    detail: ChatApprovals.detail(input, fallback: fallback), input: input)
        approval.suggestions = request["permission_suggestions"]?.arrayValue
        approval.questions = tool == ChatApprovals.questionTool ? ChatApprovals.claudeQuestions(input) : nil
        addApproval(approval)
    }
}
