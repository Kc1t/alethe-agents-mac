import AletheFoundation
import Foundation

enum CodexChatItems {
    static func started(_ state: inout ChatStreamState, _ item: JSONObject?, at now: Double) {
        guard let item else { return }
        let type = item["type"]?.stringValue
        if type == "agentMessage" {
            state.live.draft = ""
        } else if type == "reasoning" {
            state.live.thinkingSince = now
            state.live.thinking = ""
        } else if let tool = CodexChatTools.tool(item, at: now) {
            state.conversation.withOpenAssistant(at: now) { $0.blocks.append(.tool(tool)) }
        }
    }

    static func completed(_ state: inout ChatStreamState, _ item: JSONObject?, at now: Double) {
        guard let item else { return }
        let type = item["type"]?.stringValue
        if type == "agentMessage" || type == "plan" {
            appendText(&state, item["text"]?.stringValue ?? "", at: now)
            if type == "agentMessage" { state.live.draft = "" }
        } else if type == "contextCompaction" {
            CodexChatStream.compacted(&state, at: now)
        } else if type == "reasoning" {
            finishReasoning(&state, item, at: now)
        } else {
            finishTool(&state, item, at: now)
        }
    }

    static func updateTool(_ conversation: inout ChatConversation, _ id: String,
                           _ change: (inout ChatToolBlock) -> Void) {
        conversation.updateOpenAssistant { open in
            open.blocks = open.blocks.map { block in
                guard case .tool(var tool) = block, tool.id == id else { return block }
                change(&tool)
                return .tool(tool)
            }
        }
    }

    private static func appendText(_ state: inout ChatStreamState, _ text: String, at now: Double) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        state.conversation.withOpenAssistant(at: now) { $0.blocks.append(.text(ChatTextBlock(text: text))) }
    }

    private static func finishReasoning(_ state: inout ChatStreamState, _ item: JSONObject, at now: Double) {
        let text = CodexChatTools.reasoningText(item).nonEmpty ?? state.live.thinking ?? ""
        let duration = state.live.thinkingSince.map { Swift.max(0, now - $0) }
        state.conversation.withOpenAssistant(at: now) {
            $0.blocks.append(.thinking(ChatThinkingBlock(text: text, durationMs: duration)))
        }
        state.live.thinkingSince = nil
        state.live.thinking = ""
    }

    private static func finishTool(_ state: inout ChatStreamState, _ item: JSONObject, at now: Double) {
        guard let id = item["id"]?.nonEmptyString, let finished = CodexChatTools.tool(item, at: now) else { return }
        let outcome = CodexChatTools.outcome(item)
        let hasInput = finished.input.values.contains(where: isSet)
        updateTool(&state.conversation, id) { tool in
            if hasInput { tool.input = finished.input }
            tool.diffs = finished.diffs ?? tool.diffs
            tool.result = outcome.result.map(ChatStreamValues.clip) ?? tool.result
            tool.isError = outcome.isError
            tool.exitCode = outcome.exitCode
            tool.endedAt = now
        }
    }

    private static func isSet(_ value: JSONValue) -> Bool {
        if case .string(let text) = value { return !text.isEmpty }
        if case .number(let number) = value { return number != 0 && !number.isNaN }
        if case .bool(let flag) = value { return flag }
        return value != .null
    }
}
