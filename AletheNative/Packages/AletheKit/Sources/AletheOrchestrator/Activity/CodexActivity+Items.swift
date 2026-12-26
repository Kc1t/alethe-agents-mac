import AletheIntegrations
import Foundation

struct CodexItemEvent {
    let item: OrderedJSON
    let id: String
    let status: String
    let completed: Bool
    let cwd: String
    let now: UInt64

    var state: WorkerActivityItem.State { CodexActivity.state(status, completed: completed) }
    var settledState: WorkerActivityItem.State { CodexActivity.state("", completed: completed) }

    func text(_ key: String) -> String { item.text(at: key) }

    func trimmed(_ key: String) -> String? { ActivityText.nonEmpty(item.text(at: key).activityTrimmed) }
}

extension CodexActivity {
    typealias ItemHandler = @Sendable (inout WorkerActivityBuffer, CodexItemEvent) -> Void

    private static let skipped: Set<String> = ["", "userMessage", "hookPrompt", "functionCallOutput"]

    private static let itemHandlers: [String: ItemHandler] = [
        "agentMessage": { CodexActivity.message(&$0, $1) },
        "plan": { CodexActivity.message(&$0, $1) },
        "reasoning": { CodexActivity.reasoning(&$0, $1) },
        "commandExecution": { CodexActivity.command(&$0, $1) },
        "fileChange": { CodexActivity.files(&$0, $1) },
        "mcpToolCall": { CodexActivity.mcpCall(&$0, $1) },
        "dynamicToolCall": { CodexActivity.dynamicCall(&$0, $1) },
        "collabAgentToolCall": { CodexActivity.agentCall(&$0, $1) },
        "subAgentActivity": { CodexActivity.subAgent(&$0, $1) },
        "webSearch": { CodexActivity.webSearch(&$0, $1) },
        "imageView": { CodexActivity.imageView(&$0, $1) },
        "imageGeneration": { CodexActivity.imageGeneration(&$0, $1) },
        "sleep": { CodexActivity.pause(&$0, $1) },
        "contextCompaction": { CodexActivity.compaction(&$0, $1) },
        "enteredReviewMode": { CodexActivity.review(&$0, $1, text: "Review started") },
        "exitedReviewMode": { CodexActivity.review(&$0, $1, text: "Review finished") },
    ]

    static func item(_ buffer: inout WorkerActivityBuffer, _ event: ActivityEvent, completed: Bool) {
        guard let item = event.params.member("item") else { return }
        let id = item.text(at: "id")
        guard !id.isEmpty else { return }
        let type = item.text(at: "type")
        guard !skipped.contains(type) else { return }
        let itemEvent = CodexItemEvent(item: item, id: id, status: item.text(at: "status"), completed: completed,
                                       cwd: event.cwd, now: event.now)
        guard let handler = itemHandlers[type] else {
            tool(&buffer, itemEvent, text: type, state: itemEvent.state)
            return
        }
        handler(&buffer, itemEvent)
    }

    static func state(_ status: String, completed: Bool) -> WorkerActivityItem.State {
        if ["failed", "declined", "interrupted"].contains(status) { return .failed }
        return completed || status == "completed" ? .done : .running
    }

    static func tool(_ buffer: inout WorkerActivityBuffer, _ event: CodexItemEvent, text: String,
                     state: WorkerActivityItem.State, detail: String? = nil) {
        buffer.upsert(event.id, kind: .tool, now: event.now) { entry in
            entry.text = text
            entry.state = state
            if let detail { entry.detail = detail }
        }
    }

    private static func message(_ buffer: inout WorkerActivityBuffer, _ event: CodexItemEvent) {
        guard let text = event.trimmed("text") else { return }
        buffer.upsert(event.id, kind: .message, now: event.now) { $0.text = text }
    }

    private static func reasoning(_ buffer: inout WorkerActivityBuffer, _ event: CodexItemEvent) {
        let summary = ActivityText.paragraphs(event.item.member("summary"))
        guard let text = summary ?? ActivityText.paragraphs(event.item.member("content")) else { return }
        buffer.upsert(event.id, kind: .reasoning, now: event.now) { $0.text = text }
    }

    private static func command(_ buffer: inout WorkerActivityBuffer, _ event: CodexItemEvent) {
        let command = ActivityText.displayCommand(event.text("command"), actions: event.item.member("commandActions"))
        let exitCode = event.item.member("exitCode")?.intValue
        let aggregated = event.item.member("aggregatedOutput")?.stringValue
        let output = aggregated.map { ActivityText.cleanOutput(ActivityText.rawTail($0)).activityTrimmedEnd }
            .flatMap(ActivityText.nonEmpty)
        buffer.upsert(event.id, kind: .command, now: event.now) { entry in
            entry.text = command
            entry.state = event.state
            entry.exitCode = exitCode ?? entry.exitCode
            if let output {
                entry.detail = output
            } else if event.completed, let detail = entry.detail {
                entry.detail = detail.activityTrimmedEnd
            }
            if event.status == "declined", entry.detail == nil { entry.detail = "Declined" }
        }
    }

    private static func files(_ buffer: inout WorkerActivityBuffer, _ event: CodexItemEvent) {
        buffer.upsert(event.id, kind: .file, now: event.now) { entry in
            describeChanges(&entry, event.item.member("changes"), cwd: event.cwd)
            entry.state = event.state
        }
    }

    private static func mcpCall(_ buffer: inout WorkerActivityBuffer, _ event: CodexItemEvent) {
        let text = ActivityText.joinedName(event.text("server"), event.text("tool"))
        let failure = ActivityText.nonEmpty(event.item.member("error")?.text(at: "message").activityTrimmed ?? "")
        let detail = failure ?? ActivityText.resultText(event.item.member("result")?.member("content"))
        tool(&buffer, event, text: text, state: event.state, detail: detail)
    }

    private static func dynamicCall(_ buffer: inout WorkerActivityBuffer, _ event: CodexItemEvent) {
        let text = ActivityText.joinedName(event.text("namespace"), event.text("tool"))
        tool(&buffer, event, text: text, state: event.state,
             detail: ActivityText.resultText(event.item.member("contentItems")))
    }

    private static func agentCall(_ buffer: inout WorkerActivityBuffer, _ event: CodexItemEvent) {
        let prompt = event.trimmed("prompt").map { ActivityText.clip($0, ActivityLimits.hintChars) }
        tool(&buffer, event, text: ActivityText.labeled("Agent \(event.text("tool"))", prompt), state: event.state)
    }

    private static func subAgent(_ buffer: inout WorkerActivityBuffer, _ event: CodexItemEvent) {
        let kind = event.text("kind")
        let states: [String: WorkerActivityItem.State] = ["completed": .done, "interrupted": .failed]
        let text = "Subagent \(event.text("agentPath")) \(kind)"
        buffer.upsert(event.id, kind: .tool, now: event.now) { entry in
            entry.text = text
            entry.state = states[kind]
        }
    }

    private static func imageView(_ buffer: inout WorkerActivityBuffer, _ event: CodexItemEvent) {
        let path = ActivityText.nonEmpty(event.text("path")).map { ActivityText.relativePath($0, cwd: event.cwd) }
        tool(&buffer, event, text: ActivityText.labeled("View image", path), state: event.settledState)
    }

    private static func imageGeneration(_ buffer: inout WorkerActivityBuffer, _ event: CodexItemEvent) {
        tool(&buffer, event, text: "Generate image", state: event.state, detail: event.trimmed("revisedPrompt"))
    }

    private static func pause(_ buffer: inout WorkerActivityBuffer, _ event: CodexItemEvent) {
        let seconds = (event.item.member("durationMs")?.uint64Value ?? 0) / 1000
        tool(&buffer, event, text: "Wait \(seconds)s", state: event.settledState)
    }

    private static func compaction(_ buffer: inout WorkerActivityBuffer, _ event: CodexItemEvent) {
        buffer.upsert(event.id, kind: .status, now: event.now) { entry in
            entry.text = event.completed ? "Context compacted" : "Compacting context"
            entry.state = event.settledState
        }
    }

    private static func review(_ buffer: inout WorkerActivityBuffer, _ event: CodexItemEvent, text: String) {
        buffer.upsert(event.id, kind: .status, now: event.now) { $0.text = text }
    }

    private static func webSearch(_ buffer: inout WorkerActivityBuffer, _ event: CodexItemEvent) {
        tool(&buffer, event, text: webSearchText(event.item), state: event.settledState)
    }

    static func webSearchText(_ item: OrderedJSON) -> String {
        let action = item.member("action") ?? .null
        let firstQuery = (action.member("queries")?.arrayValue ?? []).compactMap(\.stringValue)
            .first { !$0.activityTrimmed.isEmpty }
        let query = (ActivityText.nonEmpty(item.text(at: "query").activityTrimmed)
            ?? ActivityText.nonEmpty(action.text(at: "query").activityTrimmed) ?? firstQuery)
            .map { ActivityText.clip($0.activityTrimmed, ActivityLimits.hintChars) }
        let url = ActivityText.nonEmpty(action.text(at: "url")).map { ActivityText.clip($0, ActivityLimits.hintChars) }
        let type = action.text(at: "type")
        if type == "openPage" { return ActivityText.labeled("Open", url) }
        guard type == "findInPage" else { return ActivityText.labeled("Search", query) }
        let pattern = ActivityText.nonEmpty(action.text(at: "pattern")).map { pattern in
            url.map { "\(pattern) in \($0)" } ?? pattern
        }
        return ActivityText.labeled("Find", pattern)
    }
}
