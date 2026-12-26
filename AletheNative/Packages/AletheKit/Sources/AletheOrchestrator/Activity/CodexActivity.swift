import AletheIntegrations
import Foundation

struct ActivityEvent {
    let method: String
    let params: OrderedJSON
    let cwd: String
    let now: UInt64
}

enum CodexActivity {
    typealias Handler = @Sendable (inout WorkerActivityBuffer, ActivityEvent) -> Void

    static func record(_ buffer: inout WorkerActivityBuffer, _ message: OrderedJSON, cwd: String, now: UInt64) {
        let method = message.text(at: "method")
        guard !method.isEmpty else {
            if let error = message.member("error") { refused(&buffer, error, now: now) }
            return
        }
        guard message.member("id") == nil else { return }
        let event = ActivityEvent(method: method, params: message.member("params") ?? .null, cwd: cwd, now: now)
        handlers[method]?(&buffer, event)
    }

    private static let handlers: [String: Handler] = [
        "turn/started": { CodexActivity.turnStarted(&$0, $1) },
        "turn/completed": { CodexActivity.turnEnded(&$0, $1) },
        "turn/failed": { CodexActivity.turnEnded(&$0, $1) },
        "turn/plan/updated": { CodexActivity.planUpdated(&$0, $1) },
        "item/started": { CodexActivity.item(&$0, $1, completed: false) },
        "item/completed": { CodexActivity.item(&$0, $1, completed: true) },
        "item/agentMessage/delta": { CodexActivity.append(&$0, $1, kind: .message) },
        "item/plan/delta": { CodexActivity.append(&$0, $1, kind: .message) },
        "item/reasoning/summaryTextDelta": { CodexActivity.append(&$0, $1, kind: .reasoning) },
        "item/reasoning/summaryPartAdded": { CodexActivity.summaryPartAdded(&$0, $1) },
        "item/commandExecution/outputDelta": { CodexActivity.outputDelta(&$0, $1) },
        "item/fileChange/patchUpdated": { CodexActivity.patchUpdated(&$0, $1) },
        "item/mcpToolCall/progress": { CodexActivity.toolProgress(&$0, $1) },
        "error": { CodexActivity.reportedError(&$0, $1) },
        "model/rerouted": { CodexActivity.rerouted(&$0, $1) },
    ]

    private static func refused(_ buffer: inout WorkerActivityBuffer, _ error: OrderedJSON, now: UInt64) {
        let message = ActivityText.nonEmpty(error.text(at: "message").activityTrimmed)
        let text = ActivityText.clip(message ?? "The worker refused a request", ActivityLimits.lineChars)
        let code = error.member("code")?.intValue
        buffer.push("error", kind: .error, now: now) { item in
            item.text = text
            item.detail = code.map { "code \($0)" }
        }
    }

    private static func turnStarted(_ buffer: inout WorkerActivityBuffer, _ event: ActivityEvent) {
        guard let turn = ActivityText.nonEmpty(event.params.member("turn")?.text(at: "id") ?? "") else { return }
        buffer.upsert("turn:\(turn):started", kind: .status, now: event.now) { $0.text = "Turn started" }
    }

    private static func turnEnded(_ buffer: inout WorkerActivityBuffer, _ event: ActivityEvent) {
        let turn = event.params.member("turn") ?? .null
        let error = turn.member("error") ?? .null
        let reason = ActivityText.nonEmpty(error.text(at: "message").activityTrimmed)
        let status = turn.text(at: "status")
        var text = "Turn completed"
        var state = WorkerActivityItem.State.done
        if event.method == "turn/failed" || status == "failed" {
            text = reason.map { "Turn failed: \(ActivityText.clip($0, ActivityLimits.lineChars))" } ?? "Turn failed"
            state = .failed
        } else if status == "interrupted" {
            text = "Turn interrupted"
            state = .failed
        }
        let detail = ActivityText.nonEmpty(error.text(at: "additionalDetails").activityTrimmed)
        let change: WorkerActivityBuffer.Change = { item in
            item.text = text
            item.state = state
            item.detail = detail
        }
        if let id = ActivityText.nonEmpty(turn.text(at: "id")) {
            buffer.upsert("turn:\(id):ended", kind: .status, now: event.now, change)
        } else {
            buffer.push("status", kind: .status, now: event.now, change)
        }
    }

    private static func planUpdated(_ buffer: inout WorkerActivityBuffer, _ event: ActivityEvent) {
        let steps = ActivityPlan.steps(event.params.member("plan"), field: "step")
        let explanation = ActivityText.nonEmpty(event.params.text(at: "explanation").activityTrimmed)
        ActivityPlan.record(&buffer, steps: steps, explanation: explanation, now: event.now)
    }

    private static func append(_ buffer: inout WorkerActivityBuffer, _ event: ActivityEvent,
                               kind: WorkerActivityItem.Kind) {
        let (id, delta) = (event.params.text(at: "itemId"), event.params.text(at: "delta"))
        guard !id.isEmpty, !delta.isEmpty else { return }
        buffer.upsert(id, kind: kind, now: event.now) { $0.text += delta }
    }

    private static func summaryPartAdded(_ buffer: inout WorkerActivityBuffer, _ event: ActivityEvent) {
        buffer.update(event.params.text(at: "itemId"), now: event.now) { item in
            if !item.text.isEmpty, !item.text.hasSuffix("\n\n") { item.text += "\n\n" }
        }
    }

    private static func outputDelta(_ buffer: inout WorkerActivityBuffer, _ event: ActivityEvent) {
        let delta = event.params.text(at: "delta")
        guard !delta.isEmpty else { return }
        buffer.update(event.params.text(at: "itemId"), now: event.now) { item in
            item.detail = ActivityText.cleanOutput((item.detail ?? "") + delta)
        }
    }

    private static func patchUpdated(_ buffer: inout WorkerActivityBuffer, _ event: ActivityEvent) {
        buffer.update(event.params.text(at: "itemId"), now: event.now) { item in
            describeChanges(&item, event.params.member("changes"), cwd: event.cwd)
        }
    }

    private static func toolProgress(_ buffer: inout WorkerActivityBuffer, _ event: ActivityEvent) {
        let progress = event.params.text(at: "message").activityTrimmed
        guard !progress.isEmpty else { return }
        buffer.update(event.params.text(at: "itemId"), now: event.now) { $0.detail = progress }
    }

    private static func reportedError(_ buffer: inout WorkerActivityBuffer, _ event: ActivityEvent) {
        let error = event.params.member("error") ?? .null
        let message = ActivityText.nonEmpty(error.text(at: "message").activityTrimmed)
        var text = ActivityText.clip(message ?? "The worker reported an error", ActivityLimits.lineChars)
        if event.params.member("willRetry")?.boolValue == true { text += " (retrying)" }
        let detail = ActivityText.nonEmpty(error.text(at: "additionalDetails").activityTrimmed)
        buffer.push("error", kind: .error, now: event.now) { item in
            item.text = text
            item.detail = detail
        }
    }

    private static func rerouted(_ buffer: inout WorkerActivityBuffer, _ event: ActivityEvent) {
        let (from, target) = (event.params.text(at: "fromModel"), event.params.text(at: "toModel"))
        guard !target.isEmpty else { return }
        buffer.push("status", kind: .status, now: event.now) { $0.text = "Model rerouted: \(from) → \(target)" }
    }

    private struct FileChange {
        let path: String
        let label: String
        let moved: String?

        var line: String { moved.map { "\(label) \(path) → \($0)" } ?? "\(label) \(path)" }
    }

    private static func fileChange(_ change: OrderedJSON, cwd: String) -> FileChange? {
        guard let path = ActivityText.nonEmpty(change.text(at: "path")) else { return nil }
        let kind = change.member("kind") ?? .null
        let label = kind.stringValue ?? kind.member("type")?.stringValue ?? "update"
        let moved = ActivityText.nonEmpty(kind.text(at: "move_path"))
        return FileChange(path: ActivityText.relativePath(path, cwd: cwd), label: label,
                          moved: moved.map { ActivityText.relativePath($0, cwd: cwd) })
    }

    static func describeChanges(_ item: inout WorkerActivityItem, _ changes: OrderedJSON?, cwd: String) {
        let listed = (changes?.arrayValue ?? []).compactMap { fileChange($0, cwd: cwd) }
        guard !listed.isEmpty else {
            if item.text.isEmpty { item.text = "File changes" }
            return
        }
        item.text = summarize(listed.map(\.path))
        item.detail = listed.map(\.line).joined(separator: "\n")
    }

    private static func summarize(_ paths: [String]) -> String {
        guard paths.count > 2 else { return paths.joined(separator: ", ") }
        return "\(paths[0]), \(paths[1]) (+\(paths.count - 2))"
    }
}
