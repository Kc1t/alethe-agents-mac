import Foundation

public enum ShellText {
    private static let escape: Unicode.Scalar = "\u{1B}"
    private static let bell: Unicode.Scalar = "\u{07}"
    private static let newline: Unicode.Scalar = "\n"
    private static let carriageReturn: Unicode.Scalar = "\r"
    private static let csiFinal: ClosedRange<Unicode.Scalar> = "@"..."~"

    public static func defaultName(_ command: String) -> String {
        command.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? "shell"
    }

    public static func stripANSI(_ text: String) -> String {
        let scalars = Array(text.unicodeScalars)
        var kept = String.UnicodeScalarView()
        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            index += 1
            guard scalar == escape else {
                kept.append(scalar)
                continue
            }
            guard index < scalars.count else { break }
            let kind = scalars[index]
            index += 1
            if kind == "[" {
                index = controlEnd(scalars, from: index)
            } else if kind == "]" {
                index = commandEnd(scalars, from: index)
            }
        }
        return String(kept)
    }

    public static func tail(_ text: String, lines: Int) -> String {
        let rows = Array(stripANSI(text).unicodeScalars)
            .split(separator: newline, omittingEmptySubsequences: false)
            .map(finalState)
        guard let last = rows.lastIndex(where: { !$0.isEmpty }) else { return "" }
        let end = last + 1
        return rows[max(0, end - max(lines, 0))..<end].joined(separator: "\n")
    }

    private static func controlEnd(_ scalars: [Unicode.Scalar], from start: Int) -> Int {
        var index = start
        while index < scalars.count {
            let scalar = scalars[index]
            index += 1
            if csiFinal.contains(scalar) { return index }
        }
        return index
    }

    private static func commandEnd(_ scalars: [Unicode.Scalar], from start: Int) -> Int {
        var index = start
        while index < scalars.count {
            let scalar = scalars[index]
            index += 1
            if scalar == bell { return index }
            if scalar == escape {
                return index < scalars.count && scalars[index] == "\\" ? index + 1 : index
            }
        }
        return index
    }

    private static func finalState(_ row: ArraySlice<Unicode.Scalar>) -> String {
        let parts = row.split(separator: carriageReturn, omittingEmptySubsequences: false)
        let part = parts.last { !$0.isEmpty } ?? []
        var view = String.UnicodeScalarView()
        view.append(contentsOf: part.reversed().drop(while: \.properties.isWhitespace).reversed())
        return String(view)
    }
}
