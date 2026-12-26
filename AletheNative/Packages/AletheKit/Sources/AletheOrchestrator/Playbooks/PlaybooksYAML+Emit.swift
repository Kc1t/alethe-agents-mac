import AletheIntegrations
import Foundation

extension PlaybooksYAML {
    public static let header = [
        "# alethe-playbooks.yaml",
        "# The lead reads this file (scripts/orchestrate.py playbook) before it plans or delegates.",
    ]

    public static func emit(_ root: OrderedJSON) -> String {
        var body = emit(root, indent: 0)
        if body.hasPrefix("\n") { body.removeFirst() }
        return (header + [body]).joined(separator: "\n") + "\n"
    }

    static let reserved: Set<String> = ["true", "false", "null", "yes", "no", "on", "off", "y", "n"]

    static func isPlain(_ text: String, colon: Bool) -> Bool {
        let scalars = Array(text.unicodeScalars)
        guard let first = scalars.first, first.isASCII, first.properties.isAlphabetic || first == "_" else {
            return false
        }
        let marks = colon ? "_.:/-" : "_./-"
        let body = scalars.allSatisfy { scalar in
            scalar.isASCII && (scalar.properties.isAlphabetic || ("0"..."9").contains(scalar)
                || marks.unicodeScalars.contains(scalar))
        }
        return body && !reserved.contains(text.lowercased()) && !text.hasSuffix(":")
    }

    static func quote(_ text: String) -> String {
        let named: [Unicode.Scalar: String] = [
            "\"": "\\\"", "\\": "\\\\", "\u{8}": "\\b", "\u{C}": "\\f", "\n": "\\n", "\r": "\\r", "\t": "\\t",
            "\u{85}": "\\N", "\u{2028}": "\\L", "\u{2029}": "\\P",
        ]
        var out = "\""
        for scalar in text.unicodeScalars {
            if let escaped = named[scalar] {
                out += escaped
            } else if scalar.value < 0x20 {
                out += "\\u" + String(format: "%04x", scalar.value)
            } else {
                out.unicodeScalars.append(scalar)
            }
        }
        return out + "\""
    }

    static func scalarText(_ value: OrderedJSON) -> String {
        if case .bool(let flag) = value { return flag ? "true" : "false" }
        if case .number(let literal) = value { return Double(literal).map(PlaybooksNumber.literal) ?? literal }
        guard case .string(let text) = value else { return "null" }
        return isPlain(text, colon: true) ? text : quote(text)
    }

    static func keyText(_ key: String) -> String { isPlain(key, colon: false) ? key : quote(key) }

    static func isScalar(_ value: OrderedJSON) -> Bool { value.arrayValue == nil && value.objectValue == nil }

    static func flat(_ items: [OrderedJSON]) -> String { "[" + items.map(scalarText).joined(separator: ", ") + "]" }

    static func flow(_ value: OrderedJSON) -> String {
        if let items = value.arrayValue { return "[" + items.map(flow).joined(separator: ", ") + "]" }
        guard let object = value.objectValue else { return scalarText(value) }
        if object.isEmpty { return "{}" }
        return "{ " + object.map { keyText($0.key) + ": " + flow($0.value) }.joined(separator: ", ") + " }"
    }

    static func inline(_ object: OrderedJSONObject) -> String {
        let entries = object.map { member in
            keyText(member.key) + ": " + (member.value.arrayValue.map(flat) ?? scalarText(member.value))
        }
        return "{ " + entries.joined(separator: ", ") + " }"
    }

    static func isInlinable(_ object: OrderedJSONObject) -> Bool {
        object.allSatisfy { isScalar($0.value) || $0.value.arrayValue?.allSatisfy(isScalar) == true }
    }

    static func emit(_ value: OrderedJSON, indent: Int) -> String {
        let pad = String(repeating: " ", count: indent)
        if let items = value.arrayValue { return emit(items, indent: indent, pad: pad) }
        guard let object = value.objectValue else { return " " + scalarText(value) }
        if object.isEmpty { return " {}" }
        if indent > 0, isInlinable(object), inline(object).utf16.count < 72 { return " " + inline(object) }
        return "\n" + object.map { pad + keyText($0.key) + ":" + emit($0.value, indent: indent + 2) }
            .joined(separator: "\n")
    }

    private static func emit(_ items: [OrderedJSON], indent: Int, pad: String) -> String {
        if items.isEmpty { return " []" }
        if items.allSatisfy(isScalar) {
            let line = flat(items)
            if line.utf16.count < 80 { return " " + line }
            return "\n" + items.map { pad + "- " + scalarText($0) }.joined(separator: "\n")
        }
        let lines = items.map { item -> String in
            guard let object = item.objectValue else {
                return pad + "- " + flow(item)
            }
            if isInlinable(object), inline(object).utf16.count < 96 { return pad + "- " + inline(object) }
            return object.members.enumerated().map { offset, member in
                pad + (offset == 0 ? "- " : "  ") + keyText(member.key) + ":" + emit(member.value, indent: indent + 4)
            }.joined(separator: "\n")
        }
        return "\n" + lines.joined(separator: "\n")
    }
}
