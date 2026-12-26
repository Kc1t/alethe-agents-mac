import Foundation

struct ChatShellCapture: Hashable, Sendable {
    static let limit = 64 * 1_024

    let limit: Int
    private(set) var bytes: [UInt8] = []
    private(set) var truncated = false

    init(limit: Int = Self.limit) {
        self.limit = limit
    }

    mutating func push(_ chunk: ArraySlice<UInt8>) {
        bytes.append(contentsOf: chunk)
        guard bytes.count > limit * 2 else { return }
        bytes.removeFirst(bytes.count - limit)
        truncated = true
    }

    func finish() -> ChatShellText {
        var kept = bytes
        var cut = truncated
        if kept.count > limit {
            kept.removeFirst(kept.count - limit)
            cut = true
        }
        var text = ChatShellText.lossy(kept)
        if cut, let newline = text.firstIndex(of: "\n") {
            text = String(text[text.index(after: newline)...])
        }
        return ChatShellText(text: ChatShellText.clean(text), truncated: cut)
    }
}

struct ChatShellText: Hashable, Sendable {
    private static let escape: Unicode.Scalar = "\u{1b}"
    private static let bell: Unicode.Scalar = "\u{7}"
    private static let finalBytes: ClosedRange<UInt32> = 0x40...0x7E

    var text: String
    var truncated: Bool

    static func lossy(_ bytes: [UInt8]) -> String {
        var scalars = String.UnicodeScalarView()
        var decoder = UTF8()
        var iterator = bytes.makeIterator()
        while true {
            let result = decoder.decode(&iterator)
            if case .scalarValue(let scalar) = result {
                scalars.append(scalar)
            } else if case .error = result {
                scalars.append("\u{FFFD}")
            } else {
                break
            }
        }
        return String(scalars)
    }

    static func clean(_ raw: String) -> String {
        let scalars = Array(raw.unicodeScalars)
        var out = ""
        var line = String.UnicodeScalarView()
        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            index += 1
            if scalar == escape {
                index = skipEscape(scalars, from: index)
            } else if scalar == "\r" {
                if index >= scalars.count || scalars[index] != "\n" { line = String.UnicodeScalarView() }
            } else if scalar == "\n" {
                out += trimmedEnd(String(line)) + "\n"
                line = String.UnicodeScalarView()
            } else if scalar == "\t" || scalar.properties.generalCategory != .control {
                line.append(scalar)
            }
        }
        out += trimmedEnd(String(line))
        while out.hasSuffix("\n") { out.removeLast() }
        return out
    }

    private static func skipEscape(_ scalars: [Unicode.Scalar], from index: Int) -> Int {
        guard index < scalars.count else { return index }
        if scalars[index] == "[" { return skipControl(scalars, from: index + 1) }
        guard scalars[index] == "]" else { return index + 1 }
        return skipCommand(scalars, from: index + 1)
    }

    private static func skipControl(_ scalars: [Unicode.Scalar], from index: Int) -> Int {
        var cursor = index
        while cursor < scalars.count {
            let value = scalars[cursor].value
            cursor += 1
            if finalBytes.contains(value) { break }
        }
        return cursor
    }

    private static func skipCommand(_ scalars: [Unicode.Scalar], from index: Int) -> Int {
        var cursor = index
        while cursor < scalars.count {
            let scalar = scalars[cursor]
            cursor += 1
            if scalar == bell { break }
            guard scalar == escape else { continue }
            if cursor < scalars.count, scalars[cursor] == "\\" { cursor += 1 }
            break
        }
        return cursor
    }

    private static func trimmedEnd(_ line: String) -> String {
        String(line.reversed().drop(while: \.isWhitespace).reversed())
    }
}
