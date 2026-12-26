import AletheIntegrations
import Foundation

public struct PlaybooksYAMLError: Error, Equatable, Sendable, CustomStringConvertible {
    public let line: Int
    public let reason: String

    public var description: String { "line \(line): \(reason)" }
}

public enum PlaybooksYAML {
    typealias Chars = [Unicode.Scalar]

    static let maxDepth = 100

    static let escapes: [Unicode.Scalar: Unicode.Scalar] = [
        "0": "\u{0}", "a": "\u{7}", "b": "\u{8}", "t": "\t", "n": "\n", "v": "\u{B}", "f": "\u{C}", "r": "\r",
        "e": "\u{1B}", " ": " ", "\"": "\"", "/": "/", "\\": "\\", "N": "\u{85}", "_": "\u{A0}",
        "L": "\u{2028}", "P": "\u{2029}",
    ]

    static let refused = [
        "null", "~", "yes", "no", "on", "off", "true", "false", ".inf", "+.inf", "-.inf", ".nan",
    ]

    static func fail(_ line: Int, _ reason: String) -> PlaybooksYAMLError {
        PlaybooksYAMLError(line: line, reason: reason)
    }

    static func isSpace(_ scalar: Unicode.Scalar?) -> Bool {
        guard let scalar else { return false }
        if scalar.value == 0xFEFF { return true }
        return scalar.value != 0x85 && scalar.properties.isWhitespace
    }

    static func isQuote(_ scalar: Unicode.Scalar?) -> Bool { scalar == "\"" || scalar == "'" }

    static func isItem(_ text: Chars) -> Bool { text == ["-"] || text.starts(with: ["-", " "]) }

    static func at(_ text: Chars, _ index: Int) -> Unicode.Scalar? { text.indices.contains(index) ? text[index] : nil }

    static func trimmed(_ text: some Collection<Unicode.Scalar>) -> Chars {
        let start = text.drop { isSpace($0) }
        return Array(start.reversed().drop { isSpace($0) }.reversed())
    }

    static func string(_ text: some Sequence<Unicode.Scalar>) -> String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: text)
        return String(view)
    }

    static func skipSpaces(_ text: Chars, _ start: Int) -> Int {
        var index = start
        while index < text.count && isSpace(text[index]) { index += 1 }
        return index
    }

    static func hasMappingColon(_ text: Chars) -> Bool {
        text.indices.contains { text[$0] == ":" && ($0 + 1 == text.count || isSpace(text[$0 + 1])) }
    }

    static func uncomment(_ text: Chars) -> Chars {
        var quote: Unicode.Scalar?
        var previous: Unicode.Scalar?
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
            } else if char == "#" && (index == 0 || isSpace(text[index - 1])) {
                return Array(text[..<index])
            } else if isQuote(char) && (previous.map { ":,[{-".unicodeScalars.contains($0) } ?? true) {
                quote = char
            }
            if !isSpace(char) { previous = char }
            index += 1
        }
        return text
    }

    static func quoted(_ text: Chars, _ start: Int, _ line: Int) throws(PlaybooksYAMLError) -> (String, Int) {
        let quote = text[start]
        var out = String.UnicodeScalarView()
        var index = start + 1
        while index < text.count {
            let char = text[index]
            if char == quote {
                guard quote == "'" && at(text, index + 1) == "'" else { return (String(out), index + 1) }
                out.append("'")
                index += 2
            } else if char == "\\" && quote == "\"" {
                index += 1
                guard index < text.count else { throw fail(line, "unfinished quoted escape") }
                index = try escape(text, index, line, into: &out)
            } else {
                out.append(char)
                index += 1
            }
        }
        throw fail(line, "unterminated quoted string")
    }

    private static func escape(
        _ text: Chars, _ index: Int, _ line: Int, into out: inout String.UnicodeScalarView
    ) throws(PlaybooksYAMLError) -> Int {
        let code = text[index]
        let widths: [Unicode.Scalar: Int] = ["x": 2, "u": 4, "U": 8]
        guard let width = widths[code] else {
            guard let mapped = escapes[code] else { throw fail(line, "unsupported escape \\\(Character(code))") }
            out.append(mapped)
            return index + 1
        }
        let digits = text[(index + 1)..<min(index + 1 + width, text.count)]
        guard digits.count == width, digits.allSatisfy({ $0.properties.isASCIIHexDigit }),
              let value = UInt32(string(digits), radix: 16) else { throw fail(line, "invalid Unicode escape") }
        guard value <= 0x10FFFF, !(0xD800...0xDFFF).contains(value), let scalar = Unicode.Scalar(value) else {
            throw fail(line, "invalid Unicode code point")
        }
        out.append(scalar)
        return index + width + 1
    }
}
