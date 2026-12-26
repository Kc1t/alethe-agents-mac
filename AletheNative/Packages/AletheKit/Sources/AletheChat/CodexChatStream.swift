import AletheFoundation
import Foundation

public enum CodexChatStream {
    typealias Handler = @Sendable (inout ChatStreamState, JSONObject, Double) -> Void

    private static let handlers: [String: Handler] = [
        "turn/started": turnStarted,
        "turn/plan/updated": applyPlan,
        "item/reasoning/summaryTextDelta": appendThinking,
        "item/reasoning/textDelta": appendThinking,
        "thread/compacted": threadCompacted,
        "item/started": itemStarted,
        "item/agentMessage/delta": appendDraft,
        "item/commandExecution/outputDelta": appendOutput,
        "item/completed": itemCompleted,
        "thread/tokenUsage/updated": applyUsage,
        "turn/completed": applyTurnCompleted,
        "error": applyError,
    ]

    public static func apply(_ message: JSONObject, to state: inout ChatStreamState, at now: Double) {
        let params = message["params"]?.objectValue ?? [:]
        if let method = message["method"]?.stringValue, let handler = handlers[method] {
            handler(&state, params, now)
        } else if message["type"]?.stringValue == "stderr", let text = message["message"]?.nonEmptyString {
            state.live.stderr = text
        }
    }

    public static func applying(_ message: JSONObject, to state: ChatStreamState, at now: Double) -> ChatStreamState {
        var next = state
        apply(message, to: &next, at: now)
        return next
    }

    public static func commandText(_ command: JSONValue?) -> String {
        let text = command?.stringValue ?? ""
        let wrapper = #/
            ^(?: "[^"]*?(?:pwsh|powershell|cmd|bash|sh)(?:\.exe)?" | \S*?(?:pwsh|powershell|cmd|bash|sh)(?:\.exe)? )
            \s+ (?:-NoProfile\s+)? (?:-Command|-c|\/c) \s+
            /#.ignoresCase()
        let match = try? wrapper.prefixMatch(in: text)
        let inner = match.map { String(text[$0.range.upperBound...]) } ?? text
        guard inner.count >= 2, inner.hasPrefix("\""), inner.hasSuffix("\"") else { return inner }
        return String(inner.dropFirst().dropLast())
    }

    static func compacted(_ state: inout ChatStreamState, at now: Double) {
        let notice = ChatBlock.notice(ChatNoticeBlock(notice: "compacted"))
        state.conversation.withOpenAssistant(at: now) { $0.blocks.append(notice) }
    }

    private static func turnStarted(_ state: inout ChatStreamState, _ params: JSONObject, _ now: Double) {
        let turnID = params["turn"]?.objectValue?["id"]?.stringValue
        tagTurn(&state.conversation, turnID)
        state.live.busy = true
        state.live.turnId = turnID
    }

    private static func threadCompacted(_ state: inout ChatStreamState, _ params: JSONObject, _ now: Double) {
        compacted(&state, at: now)
    }

    private static func itemStarted(_ state: inout ChatStreamState, _ params: JSONObject, _ now: Double) {
        CodexChatItems.started(&state, params["item"]?.objectValue, at: now)
    }

    private static func itemCompleted(_ state: inout ChatStreamState, _ params: JSONObject, _ now: Double) {
        CodexChatItems.completed(&state, params["item"]?.objectValue, at: now)
    }

    private static func appendDraft(_ state: inout ChatStreamState, _ params: JSONObject, _ now: Double) {
        state.live.draft += params["delta"]?.stringValue ?? ""
    }

    private static func applyError(_ state: inout ChatStreamState, _ params: JSONObject, _ now: Double) {
        let text = params["error"]?.objectValue?["message"]?.stringValue ?? params["message"]?.stringValue
        if let text, !text.isEmpty { state.live.stderr = text }
    }

    private static func tagTurn(_ conversation: inout ChatConversation, _ turnID: String?) {
        guard let turnID, !turnID.isEmpty else { return }
        for index in conversation.messages.indices.reversed() {
            guard case .user(var prompt) = conversation.messages[index] else { continue }
            guard prompt.turnId?.isEmpty ?? true else { return }
            prompt.turnId = turnID
            conversation.messages[index] = .user(prompt)
            return
        }
    }

    private static func applyPlan(_ state: inout ChatStreamState, _ params: JSONObject, _ now: Double) {
        let steps = params["plan"].items.compactMap(CodexChatTools.planStep)
        guard !steps.isEmpty else { return }
        let plan = ChatBlock.plan(ChatPlanBlock(steps: steps, explanation: params["explanation"]?.stringValue))
        state.conversation.withOpenAssistant(at: now) { open in
            guard let index = open.blocks.firstIndex(where: { $0.kind == "plan" }) else {
                open.blocks.append(plan)
                return
            }
            open.blocks[index] = plan
        }
    }

    private static func appendThinking(_ state: inout ChatStreamState, _ params: JSONObject, _ now: Double) {
        state.live.thinking = (state.live.thinking ?? "") + (params["delta"]?.stringValue ?? "")
    }

    private static func appendOutput(_ state: inout ChatStreamState, _ params: JSONObject, _ now: Double) {
        guard let id = params["itemId"]?.nonEmptyString, let delta = params["delta"]?.nonEmptyString else { return }
        CodexChatItems.updateTool(&state.conversation, id) { tool in
            tool.result = ChatStreamValues.clip((tool.result ?? "") + delta)
        }
    }

    private static func applyUsage(_ state: inout ChatStreamState, _ params: JSONObject, _ now: Double) {
        let usage = params["tokenUsage"]?.objectValue
        let total = usage?["last"]?.objectValue?["totalTokens"]?.finiteNumber
        if let total, total != 0 {
            let window = ChatNumber.positive(usage?["modelContextWindow"].orZero ?? 0)
            state.conversation.context = ChatContextUsage(used: total, window: window)
        }
        state.live.turnTokens = total
    }

    private static func applyTurnCompleted(_ state: inout ChatStreamState, _ params: JSONObject, _ now: Double) {
        let turn = params["turn"]?.objectValue
        let status = turn?["status"]?.stringValue
        let error = turn?["error"]?.objectValue?["message"]?.stringValue
        let duration = turn?["durationMs"]?.finiteNumber
        let tokens = state.live.turnTokens
        state.conversation.withOpenAssistant(at: now) { open in
            open.endedAt = now
            open.durationMs = duration ?? now - open.startedAt
            open.tokens = tokens
            open.interrupted = status == "interrupted" ? true : nil
            open.error = status == "failed" ? error ?? "failed" : nil
            open.blocks = ChatBlocks.closeTools(open.blocks, at: now)
        }
        state.conversation.updatedAt = now
        state.live = state.live.afterTurn
    }
}
