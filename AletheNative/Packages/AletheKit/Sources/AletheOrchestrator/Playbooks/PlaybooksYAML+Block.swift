import AletheIntegrations
import Foundation

extension PlaybooksYAML {
    struct Line {
        let number: Int
        let indent: Int
        let text: Chars
    }

    public static func parse(_ text: String) throws(PlaybooksYAMLError) -> OrderedJSON {
        var lines: [Line] = []
        for (offset, raw) in rawLines(text).enumerated() {
            let indent = raw.prefix { $0 == " " || $0 == "\t" }
            if indent.contains("\t") { throw fail(offset + 1, "tabs are not supported for indentation") }
            let content = uncomment(Array(raw[indent.count...]))
            let kept = Array(content.reversed().drop { isSpace($0) }.reversed())
            if !kept.isEmpty { lines.append(Line(number: offset + 1, indent: indent.count, text: kept)) }
        }
        guard let first = lines.first else { throw fail(1, "playbooks must not be empty") }
        if first.indent != 0 { throw fail(first.number, "top-level indentation must be zero") }
        if lines.count == 1, let opening = first.text.first, opening == "[" || opening == "{" {
            return try value(first.text, first.number)
        }
        var reader = BlockReader(lines: lines)
        let result = try reader.block(0, 0)
        if reader.index < lines.count { throw fail(lines[reader.index].number, "unexpected indentation") }
        return result
    }

    static func rawLines(_ text: String) -> [Chars] {
        var lines: [Chars] = []
        var current: Chars = []
        var afterReturn = false
        for scalar in text.unicodeScalars {
            if scalar == "\n" && afterReturn {
                afterReturn = false
                continue
            }
            afterReturn = scalar == "\r"
            if scalar == "\n" || scalar == "\r" {
                lines.append(current)
                current = []
            } else {
                current.append(scalar)
            }
        }
        lines.append(current)
        return lines
    }

    struct BlockReader {
        typealias YAML = PlaybooksYAML
        let lines: [Line]
        var index = 0

        mutating func blockEntry(
            _ text: Chars, _ line: Int, _ indent: Int, _ depth: Int
        ) throws(PlaybooksYAMLError) -> (String, OrderedJSON) {
            let (key, rest) = try YAML.entry(text, line)
            if !rest.isEmpty { return try (key, YAML.value(rest, line)) }
            let empty = "\(key) needs a value; use {} or [] for an empty collection"
            guard index < lines.count else { throw YAML.fail(line, empty) }
            let child = lines[index]
            let sibling = child.indent == indent && child.text.starts(with: ["-", " "])
            if child.indent <= indent && !sibling { throw YAML.fail(line, empty) }
            return try (key, block(child.indent, depth + 1))
        }

        mutating func block(_ indent: Int, _ depth: Int) throws(PlaybooksYAMLError) -> OrderedJSON {
            if depth > YAML.maxDepth { throw YAML.fail(lines[index].number, "YAML nesting is too deep") }
            let isList = YAML.isItem(lines[index].text)
            var list: [OrderedJSON] = []
            var map = OrderedJSONObject()
            while index < lines.count {
                let current = lines[index]
                if current.indent < indent { break }
                if current.indent != indent { throw YAML.fail(current.number, "inconsistent indentation") }
                if isList && !YAML.isItem(current.text) { break }
                if !isList && YAML.isItem(current.text) {
                    throw YAML.fail(current.number, "cannot mix a block list and mapping")
                }
                index += 1
                if isList {
                    try list.append(item(current, indent, depth))
                } else {
                    let (key, read) = try blockEntry(current.text, current.number, indent, depth)
                    try YAML.put(&map, key, read, current.number)
                }
            }
            return isList ? .array(list) : .object(map)
        }

        private mutating func item(
            _ current: Line, _ indent: Int, _ depth: Int
        ) throws(PlaybooksYAMLError) -> OrderedJSON {
            let line = current.number
            let item = YAML.trimmed(current.text.dropFirst())
            guard let first = item.first else { throw YAML.fail(line, "block list items need a scalar or mapping") }
            var mappingItem = first != "[" && first != "{" && YAML.hasMappingColon(item)
            if YAML.isQuote(first) {
                let end = try YAML.quoted(item, 0, line).1
                let rest = YAML.trimmed(item[end...])
                mappingItem = rest.first == ":" && (rest.count == 1 || YAML.isSpace(rest[1]))
            }
            guard mappingItem else { return try YAML.value(item, line) }
            let mappingIndent = indent + 1 + current.text.dropFirst().prefix { YAML.isSpace($0) }.count
            var fields = OrderedJSONObject()
            let (key, read) = try blockEntry(item, line, mappingIndent, depth + 1)
            try YAML.put(&fields, key, read, line)
            if index < lines.count && lines[index].indent > indent {
                let nested = try block(mappingIndent, depth + 1)
                guard case .object(let more) = nested else {
                    throw YAML.fail(lines[index - 1].number, "expected mapping fields after list item")
                }
                for member in more { try YAML.put(&fields, member.key, member.value, line) }
            }
            return .object(fields)
        }
    }
}
