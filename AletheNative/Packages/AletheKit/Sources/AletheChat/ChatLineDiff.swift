enum ChatLineDiff {
    static let maxCells = 250_000
    static let maxLines = 400
    static let contextLines = 3

    static func lines(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        let unified = text.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = unified.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        return lines.last?.isEmpty == true ? Array(lines.dropLast()) : lines
    }

    static func hunks(before: String, after: String, startLine: Int = 1) -> [ChatDiffHunk] {
        let script = editScript(lines(before), lines(after))
        var hunks: [ChatDiffHunk] = []
        var oldLine = startLine, newLine = startLine, index = 0
        while index < script.count {
            guard isChange(script[index]) else {
                oldLine += 1
                newLine += 1
                index += 1
                continue
            }
            let from = Swift.max(0, index - contextLines)
            let end = hunkEnd(script, from: index)
            let lead = index - from
            let lines = Array(script[from..<end])
            hunks.append(ChatDiffHunk(oldStart: oldLine - lead, newStart: newLine - lead, lines: lines))
            for line in script[index..<end] {
                if !line.hasPrefix("+") { oldLine += 1 }
                if !line.hasPrefix("-") { newLine += 1 }
            }
            index = end
        }
        return hunks
    }

    static func cap(_ diff: ChatFileDiff) -> ChatFileDiff {
        var budget = maxLines
        var hunks: [ChatDiffHunk] = []
        for hunk in diff.hunks where budget > 0 {
            var kept = hunk
            if hunk.lines.count > budget { kept.lines = Array(hunk.lines.prefix(budget)) }
            hunks.append(kept)
            budget -= hunk.lines.count
        }
        return ChatFileDiff(path: diff.path, hunks: hunks)
    }

    private static func isChange(_ line: String) -> Bool { !line.hasPrefix(" ") }

    private static func hunkEnd(_ script: [String], from index: Int) -> Int {
        var position = index, lastChange = index
        while position < script.count, position - lastChange <= contextLines * 2 {
            if isChange(script[position]) { lastChange = position }
            position += 1
        }
        return Swift.min(script.count, lastChange + contextLines + 1)
    }

    private static func editScript(_ before: [String], _ after: [String]) -> [String] {
        guard before.count * after.count <= maxCells else {
            return before.map { "-" + $0 } + after.map { "+" + $0 }
        }
        let columns = after.count + 1
        var table = [Int](repeating: 0, count: (before.count + 1) * columns)
        for row in stride(from: before.count - 1, through: 0, by: -1) {
            for column in stride(from: after.count - 1, through: 0, by: -1) {
                table[row * columns + column] = before[row] == after[column]
                    ? table[(row + 1) * columns + column + 1] + 1
                    : Swift.max(table[(row + 1) * columns + column], table[row * columns + column + 1])
            }
        }
        return walk(before, after, table: table, columns: columns)
    }

    private static func walk(_ before: [String], _ after: [String], table: [Int], columns: Int) -> [String] {
        var script: [String] = []
        var row = 0, column = 0
        while row < before.count, column < after.count {
            if before[row] == after[column] {
                script.append(" " + before[row])
                row += 1
                column += 1
            } else if table[(row + 1) * columns + column] >= table[row * columns + column + 1] {
                script.append("-" + before[row])
                row += 1
            } else {
                script.append("+" + after[column])
                column += 1
            }
        }
        script += before[row...].map { "-" + $0 }
        script += after[column...].map { "+" + $0 }
        return script
    }
}
