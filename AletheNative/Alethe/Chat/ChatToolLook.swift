import AletheChat
import AletheFoundation
import AletheOrchestrator
import Foundation

struct ChatToolLook {
    private static let icons: [String: (symbol: String, lucide: String)] = [
        "Read": ("doc.text", "file-text"), "Edit": ("square.and.pencil", "file-pen"),
        "MultiEdit": ("square.and.pencil", "file-pen"), "Write": ("doc.badge.plus", "file-plus"),
        "NotebookEdit": ("square.and.pencil", "file-pen"), "Patch": ("square.and.pencil", "file-pen"),
        "Grep": ("magnifyingglass", "search"), "Glob": ("magnifyingglass", "search"),
        "Bash": ("terminal", "square-terminal"), "WebFetch": ("globe", "earth"), "WebSearch": ("globe", "earth"),
        "TodoWrite": ("checklist", "list-todo"), "TaskCreate": ("checklist", "list-todo"),
        "TaskUpdate": ("checklist", "list-todo"), "TaskList": ("checklist", "list-todo"),
        "Task": ("cpu", "bot"), "Agent": ("cpu", "bot"), "Skill": ("sparkles", "sparkles"),
    ]
    private static let argumentKeys = ["url", "query", "description", "subject"]
    private static let fileTools: Set<String> = ["Read", "Edit", "MultiEdit", "Write", "NotebookEdit", "Patch"]
    private static let agentTools: Set<String> = ["Task", "Agent"]
    private static let aletheMarker = "alethe_"

    let tool: ChatToolBlock
    let folder: String

    private var aletheName: String? {
        guard tool.name.contains("alethe"), let range = tool.name.range(of: Self.aletheMarker, options: .backwards)
        else { return nil }
        return tool.name[range.upperBound...].replacingOccurrences(of: "_", with: " ")
    }

    var label: String { aletheName.map { "Alethe " + $0 } ?? tool.name }

    var icon: (symbol: String, lucide: String) {
        if aletheName != nil { return ("point.3.connected.trianglepath.dotted", "network") }
        return Self.icons[tool.name] ?? ("wrench.and.screwdriver", "wrench")
    }

    private var path: String? { text("file_path") ?? text("notebook_path") }
    var openPath: String? { Self.fileTools.contains(tool.name) ? path : nil }
    var failed: Bool { tool.isError == true || tool.task?.status == .failed }

    var children: [ChatBlock] {
        (tool.children ?? []).filter { block in
            if case .tool = block { return true }
            if case .text = block { return true }
            return false
        }
    }

    var progress: String? {
        if let progress = tool.task?.progress { return progress }
        let last = (tool.children ?? []).reversed().lazy.compactMap { block -> ChatToolBlock? in
            guard case .tool(let child) = block else { return nil }
            return child
        }.first
        return last.map { child in
            let look = ChatToolLook(tool: child, folder: folder)
            return look.label + " " + look.argument
        }
    }

    var command: String? { text("command") }

    var argument: String {
        let place = (path ?? text("path")).map { ChatMedia.relativePath($0, cwd: folder) }
        if let command { return Self.oneLine(command) }
        if let skill = text("skill") { return skill }
        if let tasks = tool.input["tasks"]?.arrayValue {
            return "\(tasks.count) × " + (text("label") ?? tasks.first?.stringValue ?? "")
        }
        if aletheName != nil, let name = text("name") { return name }
        if let pattern = text("pattern") { return [pattern, place].compactMap(\.self).joined(separator: " · ") }
        if let place { return place }
        if let words = Self.argumentKeys.lazy.compactMap(text).first { return Self.oneLine(words) }
        let id = tool.input["taskId"]
        guard tool.name == "TaskUpdate", let task = id?.stringValue ?? id?.intValue.map(String.init) else { return "" }
        return "#" + task + (text("status").map { " → " + $0 } ?? "")
    }

    var diffs: [ChatFileDiff] {
        if let diffs = tool.diffs { return diffs }
        return tool.endedAt == nil ? [] : ChatDiffSources.inputDiffs(tool: tool.name, input: tool.input) ?? []
    }

    var summary: String {
        guard let ended = tool.endedAt else { return "" }
        if Self.agentTools.contains(tool.name), tool.task?.status == .stopped {
            return String(localized: "chat.stopped")
        }
        if tool.isError == true { return String(localized: "chat.tool.failed") }
        let diffs = diffs
        if !diffs.isEmpty, tool.name != "Read" {
            let stats = ChatDiffSources.stats(diffs)
            return "+\(stats.added) −\(stats.removed)"
        }
        if let code = tool.exitCode, code != 0 { return format("chat.tool.exit", code) }
        if tool.name == "Read" {
            let lines = ChatToolSummary.lineCount(tool.result)
            return lines > 0 ? format("chat.tool.lines", lines) : ""
        }
        if tool.name == "Grep" || tool.name == "Glob" {
            let found = (tool.result ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return format("chat.tool.results", ChatToolSummary.lineCount(found))
        }
        if tool.name == "Edit" { return "+\(lines("new_string")) −\(lines("old_string"))" }
        if tool.name == "Write" { return format("chat.tool.lines", lines("content")) }
        return ChatText.seconds(ended - tool.startedAt)
    }

    var hasResult: Bool {
        !(tool.result ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var opens: Bool {
        hasResult || command != nil || openPath != nil || !children.isEmpty || !diffs.isEmpty
    }

    private func lines(_ key: String) -> Int { ChatToolSummary.lineCount(text(key)) }

    private func text(_ key: String) -> String? {
        guard case .string(let value) = tool.input[key], !value.isEmpty else { return nil }
        return value
    }

    private static func oneLine(_ text: String) -> String {
        String(text.prefix(300)).replacingOccurrences(of: "\n", with: " ")
    }
}
