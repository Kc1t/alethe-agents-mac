import AletheIntegrations
import Foundation

enum ClaudeActivity {
    static func record(_ buffer: inout WorkerActivityBuffer, _ message: OrderedJSON, cwd: String, now: UInt64) {
        let type = message.text(at: "type")
        if type == "assistant" {
            assistant(&buffer, message, cwd: cwd, now: now)
        } else if type == "user" {
            results(&buffer, message, now: now)
        } else if type == "result" {
            result(&buffer, message, now: now)
        } else if type == "system" {
            system(&buffer, message, now: now)
        }
    }

    private static func system(_ buffer: inout WorkerActivityBuffer, _ message: OrderedJSON, now: UInt64) {
        let subtype = message.text(at: "subtype")
        if subtype == "compact_boundary" {
            buffer.push("status", kind: .status, now: now) { $0.text = "Context compacted" }
        }
        guard subtype == "permission_denied" else { return }
        let tool = ActivityText.nonEmpty(message.text(at: "tool_name"))
        let text = ActivityText.nonEmpty(message.text(at: "message").activityTrimmed)
            .map { ActivityText.clip($0, ActivityLimits.lineChars) }
            ?? tool.map { "Permission denied: \($0)" } ?? "Permission denied"
        buffer.push("error", kind: .error, now: now) { $0.text = text }
    }

    private static func assistant(_ buffer: inout WorkerActivityBuffer, _ message: OrderedJSON, cwd: String,
                                  now: UInt64) {
        let body = message.member("message") ?? .null
        guard let blocks = body.member("content")?.arrayValue else { return }
        let nested = message.member("parent_tool_use_id").map { $0 != .null } ?? false
        let base = ActivityText.nonEmpty(message.text(at: "uuid")) ?? ActivityText.nonEmpty(body.text(at: "id"))
            ?? "assistant"
        let kinds: [String: (kind: WorkerActivityItem.Kind, field: String)] = [
            "text": (.message, "text"), "thinking": (.reasoning, "thinking"),
        ]
        for (index, block) in blocks.enumerated() {
            let type = block.text(at: "type")
            if type == "tool_use" {
                toolUse(&buffer, block, cwd: cwd, now: now)
                continue
            }
            guard let shown = kinds[type], !nested else { continue }
            let text = block.text(at: shown.field).activityTrimmed
            guard !text.isEmpty else { continue }
            buffer.upsert("\(base):\(type):\(index)", kind: shown.kind, now: now) { $0.text = text }
        }
    }

    private static func toolUse(_ buffer: inout WorkerActivityBuffer, _ block: OrderedJSON, cwd: String, now: UInt64) {
        let id = block.text(at: "id")
        guard !id.isEmpty else { return }
        let name = block.text(at: "name")
        let input = block.member("input") ?? .null
        guard name != "TodoWrite" else {
            ActivityPlan.record(&buffer, steps: ActivityPlan.steps(input.member("todos"), field: "content"),
                                explanation: nil, now: now)
            return
        }
        let shown = ClaudeTool(name: name, input: input, cwd: cwd).shown
        buffer.upsert(id, kind: shown.kind, now: now) { item in
            item.text = shown.text
            if item.state == nil { item.state = .running }
        }
    }

    private static func results(_ buffer: inout WorkerActivityBuffer, _ message: OrderedJSON, now: UInt64) {
        let blocks = message.member("message")?.member("content")?.arrayValue ?? []
        for block in blocks where block.text(at: "type") == "tool_result" {
            let failed = block.member("is_error")?.boolValue ?? false
            let output = ActivityText.resultText(block.member("content"))
            let exitCode = failed ? output.flatMap(ActivityText.exitCode(of:)) : nil
            buffer.update(block.text(at: "tool_use_id"), now: now) { item in
                item.state = failed ? .failed : .done
                item.exitCode = exitCode ?? item.exitCode
                item.detail = output
            }
        }
    }

    private static func result(_ buffer: inout WorkerActivityBuffer, _ message: OrderedJSON, now: UInt64) {
        let (headline, state) = outcome(message)
        var parts = [headline]
        if let turns = message.member("num_turns")?.uint64Value {
            parts.append("\(turns) \(turns == 1 ? "turn" : "turns")")
        }
        if let cost = message.member("total_cost_usd")?.doubleValue, cost.isFinite, cost > 0 {
            parts.append(String(format: cost < 0.01 ? "$%.4f" : "$%.2f", cost))
        }
        let text = parts.joined(separator: " · ")
        let change: WorkerActivityBuffer.Change = { item in
            item.text = text
            item.state = state
        }
        if let uuid = ActivityText.nonEmpty(message.text(at: "uuid")) {
            buffer.upsert("result:\(uuid)", kind: .status, now: now, change)
        } else {
            buffer.push("status", kind: .status, now: now, change)
        }
    }

    private static func outcome(_ message: OrderedJSON) -> (String, WorkerActivityItem.State) {
        let reason = message.text(at: "terminal_reason")
        if reason == "aborted_streaming" || reason == "aborted_tools" { return ("Interrupted", .failed) }
        guard message.member("is_error")?.boolValue == true else { return ("Completed", .done) }
        let code = ActivityText.nonEmpty(reason) ?? ActivityText.nonEmpty(message.text(at: "subtype"))
        let why = ActivityText.nonEmpty(message.text(at: "result").activityTrimmed)
            .map { ActivityText.clip($0, ActivityLimits.lineChars) }
            ?? code.map { $0.replacingOccurrences(of: "_", with: " ") }
        return (why.map { "Failed: \($0)" } ?? "Failed", .failed)
    }
}
