import Foundation

struct TerminalImageMarks {
    static let placeholder: UInt32 = 0x10EEEE

    struct Selection: Equatable {
        let clicked: UInt32
        let visible: [UInt32]
    }

    private struct Row {
        let scalars: [UInt32]
        var isImage: Bool { scalars.contains(TerminalImageMarks.placeholder) }
    }

    private let rows: [Row]
    private let clickedRow: Int
    private let clickedScalar: Int

    static func areIn(_ text: String) -> Bool { text.unicodeScalars.contains { $0.value == placeholder } }

    init?(viewport: String, row: Int, column: Int) {
        let lines = viewport.components(separatedBy: "\n")
        guard lines.indices.contains(row) else { return nil }
        var cell = 0
        var before = 0
        var hit = false
        for character in lines[row] {
            let next = cell + TerminalPaneView.cellWidth(of: String(character))
            if column >= cell, column < next {
                hit = character.unicodeScalars.first?.value == Self.placeholder
                break
            }
            cell = next
            before += Self.visible(String(character).unicodeScalars).count
        }
        guard hit else { return nil }
        rows = lines.map { Row(scalars: Self.visible($0.unicodeScalars)) }
        clickedRow = row
        clickedScalar = before
    }

    func select(in screen: ColoredScreen) -> Selection? {
        for reach in [rows.count, 8, 3, 0] {
            let range = window(reach)
            let wanted = range.flatMap { rows[$0].scalars }
            guard let start = screen.lastIndex(of: wanted) else { continue }
            let offset = range.lowerBound..<clickedRow
            let clicked = start + offset.reduce(0) { $0 + rows[$1].scalars.count } + clickedScalar
            guard let id = screen.image(at: clicked) else { continue }
            var visible: [UInt32] = []
            for index in start..<(start + wanted.count) {
                if let image = screen.image(at: index), !visible.contains(image) { visible.append(image) }
            }
            return Selection(clicked: id, visible: visible)
        }
        return nil
    }

    private func window(_ reach: Int) -> Range<Int> {
        var first = clickedRow
        var last = clickedRow
        while first > 0, rows[first - 1].isImage { first -= 1 }
        while last < rows.count - 1, rows[last + 1].isImage { last += 1 }
        return max(0, first - reach)..<min(rows.count, last + reach + 1)
    }

    private static func visible(_ scalars: String.UnicodeScalarView) -> [UInt32] {
        scalars.lazy.filter { !$0.properties.isWhitespace && $0.value != 0 }.map(\.value)
    }
}
