import AletheIntegrations
import Foundation

extension OrderedJSON {
    func member(_ key: String) -> OrderedJSON? { objectValue?[key] }

    func text(at key: String) -> String { member(key)?.stringValue ?? "" }
}

extension String {
    var activityTrimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    var activityTrimmedEnd: String {
        guard let last = unicodeScalars.lastIndex(where: { !CharacterSet.whitespacesAndNewlines.contains($0) })
        else { return "" }
        return ActivityText.string(unicodeScalars[...last])
    }
}

enum ActivityText {
    static func string<Scalars: Sequence>(_ scalars: Scalars) -> String where Scalars.Element == Unicode.Scalar {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars)
        return String(view)
    }

    static func nonEmpty(_ text: String) -> String? { text.isEmpty ? nil : text }

    static func exitCode(of output: String) -> Int? {
        let start = output.drop(while: \.isWhitespace)
        guard start.hasPrefix("Exit code ") else { return nil }
        let digits = start.dropFirst("Exit code ".count).prefix { $0.isASCII && ($0.isNumber || $0 == "-") }
        return Int(digits)
    }

    static func resultText(_ content: OrderedJSON?) -> String? {
        let text: String
        if let string = content?.stringValue {
            text = string
        } else if let blocks = content?.arrayValue {
            text = blocks.compactMap { $0.member("text")?.stringValue }.joined(separator: "\n")
        } else {
            return nil
        }
        return nonEmpty(cleanOutput(rawTail(text)).activityTrimmed)
    }

    static func paragraphs(_ list: OrderedJSON?) -> String? {
        let parts = (list?.arrayValue ?? []).compactMap(\.stringValue).map(\.activityTrimmed).filter { !$0.isEmpty }
        return nonEmpty(parts.joined(separator: "\n\n"))
    }

    static func joinedName(_ namespace: String, _ tool: String) -> String {
        if !namespace.isEmpty, !tool.isEmpty { return "\(namespace)/\(tool)" }
        if !tool.isEmpty { return tool }
        return namespace.isEmpty ? "Tool" : namespace
    }

    static func labeled(_ label: String, _ value: String?) -> String {
        value.map { "\(label) \($0)" } ?? label
    }

    static func relativePath(_ path: String, cwd: String) -> String {
        let base = Array(cwd.utf8.reversed().drop(while: isSeparator).reversed())
        let full = Array(path.utf8)
        guard !base.isEmpty, full.count > base.count, isSeparator(full[base.count]),
              zip(full, base).allSatisfy({ pair in sameByte(pair.0, pair.1) }) else { return path }
        let rest = full[base.count...].drop(while: isSeparator)
        return rest.isEmpty ? path : String(bytes: rest, encoding: .utf8) ?? path
    }

    private static func isSeparator(_ byte: UInt8) -> Bool {
        byte == UInt8(ascii: "\\") || byte == UInt8(ascii: "/")
    }

    private static func sameByte(_ left: UInt8, _ right: UInt8) -> Bool {
        lowered(left) == lowered(right) || (isSeparator(left) && isSeparator(right))
    }

    private static func lowered(_ byte: UInt8) -> UInt8 {
        (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte) ? byte + 32 : byte
    }

    static func clip(_ text: String, _ limit: Int) -> String {
        let scalars = text.unicodeScalars
        guard let cut = scalars.index(scalars.startIndex, offsetBy: limit, limitedBy: scalars.endIndex),
              cut < scalars.endIndex else { return text }
        return string(scalars[..<cut]) + "…"
    }

    static func keepHead(_ text: inout String, _ limit: Int) {
        guard text.utf8.count > limit else { return }
        text = clip(text, limit)
    }

    static func keepTail(_ text: inout String, _ limit: Int) {
        guard text.utf8.count > limit else { return }
        let count = text.unicodeScalars.count
        guard count > limit else { return }
        text = string(text.unicodeScalars.suffix(limit))
    }

    static func rawTail(_ text: String) -> String {
        let bytes = text.utf8
        guard bytes.count > ActivityLimits.rawTailBytes else { return text }
        var cut = bytes.index(bytes.endIndex, offsetBy: -ActivityLimits.rawTailBytes)
        while cut < bytes.endIndex, bytes[cut] & 0xC0 == 0x80 { cut = bytes.index(after: cut) }
        return String(bytes: bytes[cut...], encoding: .utf8) ?? text
    }
}
