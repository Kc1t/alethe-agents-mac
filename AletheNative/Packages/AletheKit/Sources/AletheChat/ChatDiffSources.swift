import AletheFoundation
import Foundation

public enum ChatDiffSources {
    public static func lineDiff(before: String, after: String, startLine: Int = 1) -> [ChatDiffHunk] {
        ChatLineDiff.hunks(before: before, after: after, startLine: startLine)
    }

    public static func parseUnifiedDiff(_ diff: String) -> [ChatDiffHunk] {
        var hunks: [ChatDiffHunk] = []
        for line in ChatLineDiff.lines(diff) {
            if let header = hunkHeader(line) {
                hunks.append(ChatDiffHunk(oldStart: header.old, newStart: header.new, lines: []))
                continue
            }
            let skipped = ["---", "+++", "\\"].contains { line.hasPrefix($0) }
            guard !hunks.isEmpty, !skipped else { continue }
            if line.hasPrefix(" ") || line.hasPrefix("+") || line.hasPrefix("-") {
                hunks[hunks.count - 1].lines.append(line)
            }
        }
        return hunks
    }

    public static func codexChangeDiff(_ change: JSONObject) -> ChatFileDiff? {
        guard let path = change["path"]?.stringValue else { return nil }
        let diff = change["diff"]?.stringValue ?? ""
        let kind = change["kind"]?.objectValue?["type"]?.stringValue ?? change["kind"]?.stringValue
        if diff.hasPrefix("@@ ") || diff.contains("\n@@ ") {
            return capped(path, parseUnifiedDiff(diff))
        }
        if kind == "add" { return capped(path, ChatLineDiff.hunks(before: "", after: diff)) }
        if kind == "delete" { return capped(path, ChatLineDiff.hunks(before: diff, after: "")) }
        return ChatFileDiff(path: path, hunks: [])
    }

    public static func claudeResultDiffs(tool name: String, result: JSONValue?) -> [ChatFileDiff]? {
        guard let record = result?.objectValue, let path = record["filePath"]?.stringValue else { return nil }
        let hunks = structuredHunks(record["structuredPatch"])
        if !hunks.isEmpty { return [capped(path, hunks)] }
        guard name == "Write", record["type"]?.stringValue == "create",
              let content = record["content"]?.stringValue else { return nil }
        return [capped(path, ChatLineDiff.hunks(before: "", after: content))]
    }

    public static func inputDiffs(tool name: String, input: JSONObject) -> [ChatFileDiff]? {
        guard let path = input["file_path"]?.stringValue else { return nil }
        let text = { (value: JSONValue?) in value?.stringValue ?? "" }
        if name == "Edit" {
            let hunks = ChatLineDiff.hunks(before: text(input["old_string"]), after: text(input["new_string"]))
            return [capped(path, hunks)]
        }
        if name == "MultiEdit", let edits = input["edits"]?.arrayValue {
            let hunks = edits.flatMap { edit in
                let record = edit.objectValue ?? [:]
                return ChatLineDiff.hunks(before: text(record["old_string"]), after: text(record["new_string"]))
            }
            return [capped(path, hunks)]
        }
        guard name == "Write" else { return nil }
        return [capped(path, ChatLineDiff.hunks(before: "", after: text(input["content"])))]
    }

    public static func stats(_ diffs: [ChatFileDiff]) -> (added: Int, removed: Int) {
        let lines = diffs.flatMap(\.hunks).flatMap(\.lines)
        return (lines.filter { $0.hasPrefix("+") }.count, lines.filter { $0.hasPrefix("-") }.count)
    }

    private static func capped(_ path: String, _ hunks: [ChatDiffHunk]) -> ChatFileDiff {
        ChatLineDiff.cap(ChatFileDiff(path: path, hunks: hunks))
    }

    private static func line(_ value: JSONValue?) -> Int {
        value?.finiteNumber.flatMap { Int(exactly: $0) } ?? 1
    }

    private static func hunkHeader(_ line: String) -> (old: Int, new: Int)? {
        guard let match = line.wholeMatch(of: /@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@.*/),
              let old = Int(match.1), let new = Int(match.2) else { return nil }
        return (old, new)
    }

    private static func structuredHunks(_ patch: JSONValue?) -> [ChatDiffHunk] {
        patch.objects.compactMap { hunk in
            guard let lines = hunk["lines"]?.arrayValue else { return nil }
            let kept = lines.compactMap(\.stringValue).filter { !$0.hasPrefix("\\") }
            return ChatDiffHunk(oldStart: line(hunk["oldStart"]), newStart: line(hunk["newStart"]), lines: kept)
        }
    }
}
