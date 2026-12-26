import AletheIntegrations
import Foundation

extension PlaybooksYAML {
    static func scalar(_ chars: Chars, _ line: Int) throws(PlaybooksYAMLError) -> OrderedJSON {
        let text = string(chars)
        guard let first = chars.first, !"&*!|>@%`,]}{[?:".unicodeScalars.contains(first),
              !["---", "...", "-"].contains(text) else { throw fail(line, "unsupported YAML syntax or missing scalar") }
        if hasMappingColon(chars) { throw fail(line, "unexpected mapping in scalar") }
        if text == "true" || text == "false" { return .bool(text == "true") }
        if refused.contains(text.lowercased()) {
            throw fail(line, "quote this scalar; only true/false booleans are supported")
        }
        if PlaybooksNumber.isInteger(chars) || PlaybooksNumber.isDecimal(chars) {
            guard let value = Double(text), value.isFinite else {
                throw fail(line, "non-finite numbers are unsupported")
            }
            return .number(PlaybooksNumber.literal(value))
        }
        if PlaybooksNumber.looksNumeric(chars) {
            throw fail(line, "unsupported numeric syntax; use a decimal number or quote it")
        }
        return .string(text)
    }

    static func put(
        _ target: inout OrderedJSONObject, _ key: String, _ value: OrderedJSON, _ line: Int
    ) throws(PlaybooksYAMLError) {
        if key == "__proto__" { throw fail(line, "the key __proto__ is reserved") }
        if target[key] != nil { throw fail(line, "duplicate mapping key '\(key)'") }
        target[key] = value
    }

    static func flowValue(
        _ text: Chars, _ start: Int, _ line: Int, _ depth: Int, flow: Bool
    ) throws(PlaybooksYAMLError) -> (OrderedJSON, Int) {
        if depth > maxDepth { throw fail(line, "YAML nesting is too deep") }
        let index = skipSpaces(text, start)
        guard index < text.count else { throw fail(line, "missing scalar value") }
        if isQuote(text[index]) {
            let (read, end) = try quoted(text, index, line)
            return (.string(read), end)
        }
        if text[index] == "[" || text[index] == "{" { return try collection(text, index, line, depth) }
        var end = index
        while end < text.count && (!flow || !",]}{".unicodeScalars.contains(text[end])) { end += 1 }
        return try (scalar(trimmed(text[index..<end]), line), end)
    }

    private static func collection(
        _ text: Chars, _ start: Int, _ line: Int, _ depth: Int
    ) throws(PlaybooksYAMLError) -> (OrderedJSON, Int) {
        let mapping = text[start] == "{"
        let closing: Unicode.Scalar = mapping ? "}" : "]"
        var map = OrderedJSONObject()
        var list: [OrderedJSON] = []
        var index = skipSpaces(text, start + 1)
        if at(text, index) == closing { return (mapping ? .object(map) : .array(list), index + 1) }
        while index < text.count {
            if mapping {
                index = try flowEntry(text, index, line, depth, into: &map)
            } else {
                let (read, end) = try flowValue(text, index, line, depth + 1, flow: true)
                list.append(read)
                index = end
            }
            index = skipSpaces(text, index)
            if at(text, index) == closing { return (mapping ? .object(map) : .array(list), index + 1) }
            guard at(text, index) == "," else { throw fail(line, "expected ',' or '\(Character(closing))'") }
            index = skipSpaces(text, index + 1)
            if index == text.count || text[index] == closing { throw fail(line, "missing value after ','") }
        }
        throw fail(line, "unclosed flow collection, expected '\(Character(closing))'")
    }

    private static func flowEntry(
        _ text: Chars, _ start: Int, _ line: Int, _ depth: Int, into map: inout OrderedJSONObject
    ) throws(PlaybooksYAMLError) -> Int {
        var index = start
        let key: OrderedJSON
        if isQuote(text[index]) {
            let (read, end) = try quoted(text, index, line)
            key = .string(read)
            index = end
        } else {
            var end = index
            while end < text.count && !":,{}[]".unicodeScalars.contains(text[end]) { end += 1 }
            key = try scalar(trimmed(text[index..<end]), line)
            index = end
        }
        index = skipSpaces(text, index)
        guard let name = key.stringValue, !name.isEmpty, name != "<<" else {
            throw fail(line, "flow mapping keys must be non-empty strings")
        }
        guard at(text, index) == ":" else { throw fail(line, "expected ':' in flow mapping") }
        let (read, end) = try flowValue(text, index + 1, line, depth + 1, flow: true)
        try put(&map, name, read, line)
        return end
    }

    static func value(_ text: Chars, _ line: Int) throws(PlaybooksYAMLError) -> OrderedJSON {
        let (read, end) = try flowValue(text, 0, line, 0, flow: false)
        if !trimmed(text[end...]).isEmpty { throw fail(line, "unexpected text after value") }
        return read
    }

    static func entry(_ text: Chars, _ line: Int) throws(PlaybooksYAMLError) -> (String, Chars) {
        var quote: Unicode.Scalar?
        var index = 0
        while index < text.count {
            let char = text[index]
            if let open = quote {
                if char == "\\" && open == "\"" {
                    index += 2
                    continue
                }
                if char == open {
                    if open == "'" && at(text, index + 1) == "'" {
                        index += 2
                        continue
                    }
                    quote = nil
                }
            } else if index == 0 && isQuote(char) {
                quote = char
            } else if char == ":" && (index + 1 == text.count || isSpace(text[index + 1])) {
                return try (key(Array(text[..<index]), line), trimmed(text[(index + 1)...]))
            }
            index += 1
        }
        throw fail(line, "expected a block mapping entry")
    }

    private static func key(_ text: Chars, _ line: Int) throws(PlaybooksYAMLError) -> String {
        guard let key = try value(trimmed(text), line).stringValue, !key.isEmpty, key != "<<" else {
            throw fail(line, "mapping keys must be non-empty strings; merges are unsupported")
        }
        return key
    }
}

enum PlaybooksNumber {
    typealias Chars = [Unicode.Scalar]

    static func isDigit(_ scalar: Unicode.Scalar) -> Bool { ("0"..."9").contains(scalar) }

    static func unsigned(_ chars: Chars) -> ArraySlice<Unicode.Scalar> {
        chars.first == "-" || chars.first == "+" ? chars.dropFirst() : chars[...]
    }

    static func isInteger(_ chars: Chars) -> Bool {
        let body = unsigned(chars)
        guard let first = body.first, body.allSatisfy(isDigit) else { return false }
        return first != "0" || body.count == 1
    }

    static func isDecimal(_ chars: Chars) -> Bool {
        var body = unsigned(chars)
        let exponent = body.firstIndex { $0 == "e" || $0 == "E" }
        if let exponent {
            var power = body[(exponent + 1)...]
            if power.first == "-" || power.first == "+" { power = power.dropFirst() }
            guard !power.isEmpty, power.allSatisfy(isDigit) else { return false }
            body = body[..<exponent]
        }
        let parts = body.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.allSatisfy({ $0.allSatisfy(isDigit) }) else { return false }
        let whole = parts.first?.count ?? 0
        let fraction = parts.count > 1 ? parts[1].count : 0
        return whole > 0 || (parts.count > 1 && fraction > 0)
    }

    static func looksNumeric(_ chars: Chars) -> Bool {
        let body = unsigned(chars)
        guard let first = body.first, isDigit(first) else { return false }
        let allowed = "0123456789_:xXoObBabcdefABCDEF.".unicodeScalars
        return body.allSatisfy { allowed.contains($0) }
    }

    static func literal(_ value: Double) -> String {
        if value == value.rounded(), abs(value) < 1e15 { return String(Int64(value)) }
        return String(value)
    }
}
