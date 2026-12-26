import AletheFoundation

enum ClaudeChatDeltas {
    static func apply(_ state: inout ChatStreamState, _ event: JSONObject, at now: Double) {
        let parent = event["parent_tool_use_id"]?.nonEmptyString
        guard let inner = event["event"]?.objectValue, parent == nil else { return }
        state.live.retry = nil
        let type = inner["type"]?.stringValue
        if type == "content_block_start", let block = inner["content_block"]?.objectValue {
            start(&state, block, at: now)
        } else if type == "content_block_delta", let delta = inner["delta"]?.objectValue {
            apply(delta: delta, to: &state)
        }
    }

    private static func start(_ state: inout ChatStreamState, _ block: JSONObject, at now: Double) {
        let type = block["type"]?.stringValue
        if type == "thinking" {
            state.live.thinkingSince = now
            state.live.thinking = ""
        } else if type == "text" {
            state.live.draft = ""
        } else if type == "tool_use", let id = block["id"]?.nonEmptyString {
            let tool = ChatToolBlock(id: id, name: block["name"]?.stringValue ?? "Tool", startedAt: now)
            state.conversation.withOpenAssistant(at: now) { $0.blocks = ChatBlocks.merge($0.blocks, [.tool(tool)]) }
            state.live.toolJSON = ChatToolJSON(id: id)
        }
    }

    private static func apply(delta: JSONObject, to state: inout ChatStreamState) {
        let type = delta["type"]?.stringValue
        if type == "text_delta" {
            state.live.draft += delta["text"]?.stringValue ?? ""
        } else if type == "thinking_delta" {
            state.live.thinking = (state.live.thinking ?? "") + (delta["thinking"]?.stringValue ?? "")
        } else if type == "input_json_delta", let pending = state.live.toolJSON {
            streamInput(delta["partial_json"]?.stringValue ?? "", pending: pending, into: &state)
        }
    }

    private static func streamInput(_ chunk: String, pending: ChatToolJSON, into state: inout ChatStreamState) {
        guard pending.json.count < ChatStreamValues.streamedHead else { return }
        let json = String((pending.json + chunk).prefix(ChatStreamValues.streamedHead))
        let input = ChatStreamValues.streamedInput(json)
        if !input.isEmpty {
            state.conversation.updateOpenAssistant { open in
                open.blocks = open.blocks.map { block in
                    guard case .tool(var tool) = block, tool.id == pending.id else { return block }
                    tool.input = input
                    return .tool(tool)
                }
            }
        }
        state.live.toolJSON = ChatToolJSON(id: pending.id, json: json)
    }
}
