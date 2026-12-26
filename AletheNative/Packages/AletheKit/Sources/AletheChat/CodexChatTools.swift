import AletheFoundation
import Foundation

struct CodexToolOutcome {
    var result: String?
    var isError: Bool
    var exitCode: Int?
}

enum CodexChatTools {
    typealias Builder = @Sendable (JSONObject) -> (name: String, input: JSONObject)

    private static let builders: [String: Builder] = [
        "commandExecution": command,
        "collabAgentToolCall": agent,
        "dynamicToolCall": dynamic,
        "imageView": imageView,
        "mcpToolCall": mcp,
        "webSearch": webSearch,
    ]

    static func tool(_ item: JSONObject, at now: Double) -> ChatToolBlock? {
        let id = item["id"]?.stringValue ?? "tool-\(ChatNumber.text(now))"
        let type = item["type"]?.stringValue ?? ""
        if type == "fileChange" { return fileChange(item, id: id, at: now) }
        guard let built = builders[type]?(item) else { return nil }
        return ChatToolBlock(id: id, name: built.name, input: built.input, startedAt: now)
    }

    static func outcome(_ item: JSONObject) -> CodexToolOutcome {
        let status = item["status"]?.stringValue
        let refused = status == "failed" || status == "declined"
        if item["type"]?.stringValue == "commandExecution" {
            let exit = item["exitCode"]?.finiteNumber.flatMap { Int(exactly: $0) }
            let failed = (exit.map { $0 != 0 } ?? false) || refused
            return CodexToolOutcome(result: item["aggregatedOutput"]?.stringValue, isError: failed, exitCode: exit)
        }
        guard item["type"]?.stringValue == "mcpToolCall" else { return CodexToolOutcome(isError: refused) }
        if let error = item["error"]?.objectValue {
            return CodexToolOutcome(result: error["message"]?.stringValue ?? rendered(.object(error)), isError: true)
        }
        guard let result = item["result"]?.objectValue else { return CodexToolOutcome(isError: false) }
        let text = ChatStreamValues.toolResultText(result["content"])
        return CodexToolOutcome(result: text.isEmpty ? rendered(.object(result)) : text,
                                isError: result["isError"]?.boolValue == true)
    }

    static func reasoningText(_ item: JSONObject) -> String {
        (item["summary"].items + item["content"].items).compactMap { part in
            part.stringValue ?? part.objectValue?["text"]?.stringValue
        }.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    static func planStep(_ raw: JSONValue) -> ChatPlanStep? {
        guard let step = raw.objectValue, let text = step["step"]?.nonEmptyString else { return nil }
        let status = step["status"]?.stringValue
        if status == "completed" { return ChatPlanStep(text: text, status: .completed) }
        let started = status == "inProgress" || status == "in_progress"
        return ChatPlanStep(text: text, status: started ? .inProgress : .pending)
    }

    private static func command(_ item: JSONObject) -> (name: String, input: JSONObject) {
        ("Bash", ["command": .string(CodexChatStream.commandText(item["command"]))])
    }

    private static func agent(_ item: JSONObject) -> (name: String, input: JSONObject) {
        let prompt = item["prompt"]?.stringValue ?? item["tool"]?.stringValue ?? ""
        return ("Agent", ["description": .string(prompt)])
    }

    private static func dynamic(_ item: JSONObject) -> (name: String, input: JSONObject) {
        (item["tool"]?.stringValue ?? "Tool", item["arguments"]?.objectValue ?? [:])
    }

    private static func imageView(_ item: JSONObject) -> (name: String, input: JSONObject) {
        ("Read", ["file_path": .string(item["path"]?.stringValue ?? "")])
    }

    private static func mcp(_ item: JSONObject) -> (name: String, input: JSONObject) {
        let parts: [String?] = [item["server"]?.nonEmptyString, item["tool"]?.nonEmptyString]
        let name = parts.compactMap(\.self).joined(separator: ".")
        return (name.isEmpty ? "MCP" : name, item["arguments"]?.objectValue ?? [:])
    }

    private static func webSearch(_ item: JSONObject) -> (name: String, input: JSONObject) {
        ("WebSearch", ["query": .string(item["query"]?.stringValue ?? "")])
    }

    private static func fileChange(_ item: JSONObject, id: String, at now: Double) -> ChatToolBlock {
        let diffs = item["changes"].objects.compactMap(ChatDiffSources.codexChangeDiff)
        let paths = diffs.map(\.path)
        let input: JSONObject = paths.count == 1
            ? ["file_path": .string(paths[0])]
            : ["description": .string(paths.joined(separator: ", "))]
        var tool = ChatToolBlock(id: id, name: "Patch", input: input, startedAt: now)
        tool.diffs = diffs
        return tool
    }

    private static func rendered(_ value: JSONValue) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(value)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
}
