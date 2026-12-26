import AletheFoundation
import Foundation

public enum ClaudeChatStream {
    typealias Handler = @Sendable (inout ChatStreamState, JSONObject, Double) -> Void

    private static let handlers: [String: Handler] = [
        "system": { ClaudeChatSystem.apply(&$0, $1, at: $2) },
        "stream_event": { ClaudeChatDeltas.apply(&$0, $1, at: $2) },
        "assistant": { applyAssistant(&$0, $1, at: $2) },
        "user": { applyUser(&$0, $1, at: $2) },
        "result": { applyResult(&$0, $1, at: $2) },
        "stderr": { state, event, _ in
            if let message = event["message"]?.nonEmptyString { state.live.stderr = message }
        },
    ]

    public static func apply(_ event: JSONObject, to state: inout ChatStreamState, at now: Double) {
        guard let type = event["type"]?.stringValue, let handler = handlers[type] else { return }
        handler(&state, event, now)
    }

    public static func applying(_ event: JSONObject, to state: ChatStreamState, at now: Double) -> ChatStreamState {
        var next = state
        apply(event, to: &next, at: now)
        return next
    }

    static func blocks(_ content: [JSONValue], live: inout ChatLive, at now: Double) -> [ChatBlock] {
        var blocks: [ChatBlock] = []
        for block in content.compactMap(\.objectValue) {
            let type = block["type"]?.stringValue
            if type == "text" {
                let text = block["text"]?.stringValue ?? ""
                let blank = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                if !blank { blocks.append(.text(ChatTextBlock(text: text))) }
                live.draft = ""
            } else if type == "thinking" {
                let text = block["thinking"]?.nonEmptyString ?? live.thinking ?? ""
                let duration = live.thinkingSince.map { Swift.max(0, now - $0) }
                blocks.append(.thinking(ChatThinkingBlock(text: text, durationMs: duration)))
                live.thinkingSince = nil
                live.thinking = ""
            } else if type == "tool_use" {
                let id = block["id"]?.stringValue ?? "tool-\(ChatNumber.text(now))-\(blocks.count)"
                let name = block["name"]?.stringValue ?? "Tool"
                let input = block["input"]?.objectValue ?? [:]
                blocks.append(.tool(ChatToolBlock(id: id, name: name, input: input, startedAt: now)))
                live.toolJSON = nil
            }
        }
        return blocks
    }

    private static func applyAssistant(_ state: inout ChatStreamState, _ event: JSONObject, at now: Double) {
        let message = event["message"]?.objectValue
        let content = message?["content"].items
        let model = message?["model"]?.stringValue
        if let parent = event["parent_tool_use_id"]?.nonEmptyString {
            var ignored = ChatLive.idle
            let visible = blocks(content ?? [], live: &ignored, at: now).filter { $0.kind != "thinking" }
            guard !visible.isEmpty else { return }
            state.conversation.updateTool(parent) { $0.children = ChatBlocks.merge($0.children ?? [], visible) }
            return
        }
        if model?.hasPrefix("<") != true, let used = ChatStreamValues.contextUsed(message?["usage"]?.objectValue) {
            state.conversation.context = ChatContextUsage(used: used, window: state.conversation.context?.window)
        }
        let landed = blocks(content ?? [], live: &state.live, at: now)
        guard !landed.isEmpty else { return }
        let uuid = event["uuid"]?.stringValue
        state.conversation.withOpenAssistant(at: now) { open in
            open.model = model ?? open.model
            open.lastUuid = uuid ?? open.lastUuid
            open.blocks = ChatBlocks.merge(open.blocks, landed)
        }
    }

    private static func applyUser(_ state: inout ChatStreamState, _ event: JSONObject, at now: Double) {
        let content = event["message"]?.objectValue?["content"]
        let results = content.objects.filter { $0["type"]?.stringValue == "tool_result" }
        guard !results.isEmpty else { return }
        let extra = event["tool_use_result"]
        if let parent = event["parent_tool_use_id"]?.nonEmptyString {
            state.conversation.updateTool(parent) { $0.children = resolve($0.children ?? [], results, extra, at: now) }
            return
        }
        let uuid = event["uuid"]?.stringValue
        state.conversation.updateOpenAssistant { open in
            open.lastUuid = uuid ?? open.lastUuid
            open.blocks = resolve(open.blocks, results, extra, at: now)
        }
    }

    private static func resolve(_ blocks: [ChatBlock], _ results: [JSONObject], _ extra: JSONValue?,
                                at now: Double) -> [ChatBlock] {
        blocks.map { block in
            guard case .tool(var tool) = block,
                  let match = results.first(where: { $0["tool_use_id"]?.stringValue == tool.id }) else { return block }
            let failed = match["is_error"].isTrue
            tool.result = ChatStreamValues.clip(ChatStreamValues.toolResultText(match["content"]))
            tool.isError = failed
            tool.endedAt = now
            if results.count == 1, !failed {
                tool.diffs = ChatDiffSources.claudeResultDiffs(tool: tool.name, result: extra) ?? tool.diffs
            }
            return .tool(tool)
        }
    }

    private static func applyResult(_ state: inout ChatStreamState, _ event: JSONObject, at now: Double) {
        let interrupted = event["subtype"]?.stringValue == "error_during_execution" && state.live.interrupting
        let tokens = ChatStreamValues.totalTokens(event["usage"]?.objectValue)
        let cost = event["total_cost_usd"]?.finiteNumber.flatMap(ChatNumber.positive)
        let duration = event["duration_ms"]?.finiteNumber
        state.conversation.sessionId = event["session_id"]?.stringValue ?? state.conversation.sessionId
        let window = ChatStreamValues.contextWindow(event["modelUsage"]?.objectValue)
        if let window, state.conversation.context != nil {
            state.conversation.context?.window = window
        }
        let error = ClaudeChatSystem.resultError(event, interrupted: interrupted)
        state.conversation.withOpenAssistant(at: now) { open in
            open.endedAt = now
            open.durationMs = duration ?? now - open.startedAt
            open.tokens = tokens
            open.costUsd = cost
            open.error = error
            open.interrupted = interrupted ? true : nil
            open.blocks = ChatBlocks.closeTools(open.blocks, at: now)
        }
        state.conversation.updatedAt = now
        state.live = state.live.afterTurn
    }
}
