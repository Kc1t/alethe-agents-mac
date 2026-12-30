import Foundation

struct ColoredScreen {
    private var scalars: [UInt32] = []
    private var images: [Int: UInt32] = [:]

    init(vt dump: String) {
        var color: UInt32?
        var iterator = dump.unicodeScalars.makeIterator()
        while let scalar = iterator.next() {
            if scalar == "\u{1b}" {
                Self.skipSequence(&iterator, color: &color)
            } else if !scalar.properties.isWhitespace, scalar.value != 0 {
                if scalar.value == TerminalImageMarks.placeholder, let color { images[scalars.count] = color }
                scalars.append(scalar.value)
            }
        }
    }

    func image(at index: Int) -> UInt32? { images[index] }

    func lastIndex(of wanted: [UInt32]) -> Int? {
        guard let first = wanted.first, wanted.count <= scalars.count else { return nil }
        var start = scalars.count - wanted.count
        while start >= 0 {
            if scalars[start] == first, scalars[start..<(start + wanted.count)].elementsEqual(wanted) { return start }
            start -= 1
        }
        return nil
    }

    private static func skipSequence(_ iterator: inout String.UnicodeScalarView.Iterator, color: inout UInt32?) {
        guard let kind = iterator.next() else { return }
        if kind == "[" {
            var parameters = ""
            while let next = iterator.next() {
                if (0x40...0x7e).contains(next.value) {
                    if next == "m" { applyStyle(parameters, to: &color) }
                    return
                }
                parameters.unicodeScalars.append(next)
            }
        } else if kind == "]" || kind == "P" || kind == "_" {
            var previous: Unicode.Scalar?
            while let next = iterator.next() {
                if next == "\u{07}" || (previous == "\u{1b}" && next == "\\") { return }
                previous = next
            }
        } else if kind == "(" || kind == ")" {
            _ = iterator.next()
        }
    }

    private static func applyStyle(_ parameters: String, to color: inout UInt32?) {
        let codes = parameters.split(omittingEmptySubsequences: false) { $0 == ";" || $0 == ":" }
            .map { UInt32($0) ?? 0 }
        var index = 0
        while index < codes.count {
            let code = codes[index]
            let mode = index + 1 < codes.count ? codes[index + 1] : 0
            let length = code == 38 || code == 48 || code == 58 ? (mode == 2 ? 5 : mode == 5 ? 3 : 1) : 1
            if code == 38, mode == 2, index + 4 < codes.count {
                color = codes[index + 2] << 16 | codes[index + 3] << 8 | codes[index + 4]
            } else if code == 38, mode == 5, index + 2 < codes.count {
                color = codes[index + 2]
            } else if code == 0 || code == 39 || (30...37).contains(code) || (90...97).contains(code) {
                color = nil
            }
            index += length
        }
    }
}
