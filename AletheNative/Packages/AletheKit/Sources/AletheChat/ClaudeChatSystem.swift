import AletheFoundation

enum ClaudeChatSystem {
    private static let taskEvents: Set<String> = ["task_started", "task_progress", "task_updated", "task_notification"]

    private static let handlers: [String: ClaudeChatStream.Handler] = [
        "init": { state, event, _ in
            state.conversation.sessionId = event["session_id"]?.stringValue ?? state.conversation.sessionId
            state.conversation.resolvedModel = event["model"]?.stringValue ?? state.conversation.resolvedModel
            state.conversation.resumeAt = nil
        },
        "status": { state, event, _ in
            if event["status"]?.stringValue == "requesting", !state.live.busy { state.live.busy = true }
        },
        "compact_boundary": { state, event, now in
            let tokens = ChatNumber.positive(event["compact_metadata"]?.objectValue?["pre_tokens"].orZero ?? 0)
            state.conversation.withOpenAssistant(at: now) {
                $0.blocks.append(.notice(ChatNoticeBlock(notice: "compacted", tokens: tokens)))
            }
            state.conversation.context = nil
        },
        "api_retry": { state, event, _ in
            let attempt = ChatNumber.positive(event["attempt"].orZero) ?? 1
            state.live.retry = ChatRetry(attempt: attempt, max: ChatNumber.positive(event["max_retries"].orZero))
        },
    ]

    static func apply(_ state: inout ChatStreamState, _ event: JSONObject, at now: Double) {
        state.conversation.permissionMode = ChatStreamValues.permissionMode(event["permissionMode"])
            ?? state.conversation.permissionMode
        guard let subtype = event["subtype"]?.stringValue else { return }
        if taskEvents.contains(subtype) {
            applyTask(&state, event, subtype: subtype)
            return
        }
        handlers[subtype]?(&state, event, now)
    }

    static func resultError(_ event: JSONObject, interrupted: Bool) -> String? {
        let subtype = event["subtype"]?.stringValue
        let failed = event["is_error"].isTrue || (event["subtype"] != nil && subtype != "success")
        guard failed, !interrupted else { return nil }
        if subtype == "error_max_turns" { return "error_max_turns" }
        let errors = event["errors"].items.compactMap(\.stringValue).joined(separator: "\n")
        return event["result"]?.nonEmptyString ?? (errors.isEmpty ? nil : errors) ?? subtype?.nonEmpty ?? "error"
    }

    private static func applyTask(_ state: inout ChatStreamState, _ event: JSONObject, subtype: String) {
        guard let toolID = event["tool_use_id"]?.stringValue else { return }
        let starting = subtype == "task_started" || subtype == "task_progress"
        let reported = ChatStreamValues.taskStatus(event["status"])
            ?? ChatStreamValues.taskStatus(event["patch"]?.objectValue?["status"])
        let status = starting ? ChatTaskStatus.running : reported
        let progress = subtype == "task_progress" ? event["description"]?.stringValue : nil
        state.conversation.updateTool(toolID) { tool in
            let next = status ?? tool.task?.status ?? .running
            tool.task = ChatToolTask(status: next, progress: status == .running ? progress ?? tool.task?.progress : nil)
        }
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
