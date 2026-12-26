import AletheIntegrations
import Foundation

struct ClaudeTool {
    typealias Shown = (kind: WorkerActivityItem.Kind, text: String)

    static let hintKeys = [
        "description", "subject", "command", "file_path", "path", "pattern", "query", "url", "skill", "prompt",
    ]

    let name: String
    let input: OrderedJSON
    let cwd: String

    func field(_ key: String) -> String? { ActivityText.nonEmpty(input.text(at: key).activityTrimmed) }

    func path(_ key: String) -> String? { field(key).map { ActivityText.relativePath($0, cwd: cwd) } }

    func hint(_ key: String) -> String? { field(key).map { ActivityText.clip($0, ActivityLimits.hintChars) } }

    func labeled(_ key: String) -> Shown { (.tool, ActivityText.labeled(name, hint(key))) }

    private static let known: [String: @Sendable (ClaudeTool) -> Shown] = [
        "Bash": { (.command, $0.field("command") ?? $0.name) },
        "Edit": { (.file, $0.path("file_path") ?? $0.name) },
        "Write": { (.file, $0.path("file_path") ?? $0.name) },
        "MultiEdit": { (.file, $0.path("file_path") ?? $0.name) },
        "NotebookEdit": { (.file, $0.path("notebook_path") ?? $0.name) },
        "Read": { (.tool, ActivityText.labeled($0.name, $0.path("file_path"))) },
        "Grep": { $0.grep },
        "Glob": { $0.labeled("pattern") },
        "WebFetch": { $0.labeled("url") },
        "WebSearch": { $0.labeled("query") },
        "Agent": { (.tool, ActivityText.labeled("Agent", $0.hint("description"))) },
        "Task": { (.tool, ActivityText.labeled("Agent", $0.hint("description"))) },
    ]

    var shown: Shown {
        if let known = Self.known[name] { return known(self) }
        let rest = name.dropFirst(5)
        if name.hasPrefix("mcp__"), let split = rest.range(of: "__") {
            let (server, tool) = (String(rest[..<split.lowerBound]), String(rest[split.upperBound...]))
            return (.tool, ActivityText.joinedName(server, tool))
        }
        let summary = Self.hintKeys.lazy.compactMap { hint($0) }.first
        return (.tool, ActivityText.labeled(ActivityText.nonEmpty(name) ?? "Tool", summary))
    }

    private var grep: Shown {
        let pattern = hint("pattern").map { pattern in path("path").map { "\(pattern) in \($0)" } ?? pattern }
        return (.tool, ActivityText.labeled(name, pattern))
    }
}
