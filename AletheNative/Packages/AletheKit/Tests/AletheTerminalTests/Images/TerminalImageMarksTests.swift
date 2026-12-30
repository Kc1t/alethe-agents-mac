@testable import AletheTerminal
import Foundation
import Testing

@Suite struct TerminalImageMarksTests {
    private static let marks = ["\u{0305}", "\u{030D}", "\u{030E}", "\u{0310}"]

    private func image(row: Int, width: Int) -> String {
        (0..<width).map { "\u{10EEEE}" + Self.marks[row] + Self.marks[$0] }.joined()
    }

    private func colored(_ id: UInt32, _ text: String) -> String {
        "\u{1b}[0m\u{1b}[38;2;\(id >> 16);\(id >> 8 & 0xff);\(id & 0xff)m\(text)\u{1b}[0m"
    }

    private func dump(_ first: UInt32, _ second: UInt32) -> String {
        (0..<2).map { row in
            "  " + colored(first, image(row: row, width: 3)) + "  " + colored(second, image(row: row, width: 3))
        }
        .joined(separator: "\r\n")
    }

    private var viewport: String {
        (0..<2).map { "  " + image(row: $0, width: 3) + "  " + image(row: $0, width: 3) }.joined(separator: "\n")
    }

    @Test func knowsWhenTheTextHasAnImage() {
        #expect(TerminalImageMarks.areIn("text \(image(row: 0, width: 3))"))
        #expect(!TerminalImageMarks.areIn("text only"))
    }

    @Test func findsTheImageUnderTheCell() throws {
        let screen = ColoredScreen(vt: "before\r\n" + dump(2_754_732, 13_943_094) + "\r\nafter")
        let text = "before\n" + viewport + "\nafter"
        let left = try #require(TerminalImageMarks(viewport: text, row: 1, column: 2))
        #expect(left.select(in: screen) == .init(clicked: 2_754_732, visible: [2_754_732, 13_943_094]))
        let right = try #require(TerminalImageMarks(viewport: text, row: 2, column: 9))
        #expect(right.select(in: screen)?.clicked == 13_943_094)
    }

    @Test func textAroundAnImageIsNotAnImage() {
        #expect(TerminalImageMarks(viewport: viewport, row: 0, column: 0) == nil)
        #expect(TerminalImageMarks(viewport: viewport, row: 0, column: 5) == nil)
        #expect(TerminalImageMarks(viewport: viewport, row: 5, column: 2) == nil)
        #expect(TerminalImageMarks(viewport: "plain text", row: 0, column: 2) == nil)
    }

    @Test func twoImagesOfTheSameSizeAreToldApartByTheTextAround() throws {
        let screen = ColoredScreen(vt: "one\r\n" + dump(7, 8) + "\r\ntwo\r\n" + dump(9, 10) + "\r\nthree")
        let older = try #require(TerminalImageMarks(viewport: "one\n" + viewport + "\ntwo", row: 1, column: 2))
        #expect(older.select(in: screen)?.clicked == 7)
        let newer = try #require(TerminalImageMarks(viewport: "two\n" + viewport + "\nthree", row: 1, column: 2))
        #expect(newer.select(in: screen)?.clicked == 9)
    }

    @Test func aLineThatChangedBelowDoesNotHideTheImage() throws {
        let filler = (0..<12).map { "line \($0)" }
        let screen = ColoredScreen(vt: (["top"] + [dump(7, 8)] + filler + ["spinner 2"]).joined(separator: "\r\n"))
        let text = (["top"] + [viewport] + filler + ["spinner 1"]).joined(separator: "\n")
        #expect(try #require(TerminalImageMarks(viewport: text, row: 1, column: 2)).select(in: screen)?.clicked == 7)
    }

    @Test func paletteColorsNameSmallImages() throws {
        let screen = ColoredScreen(vt: "\u{1b}[38;5;42m" + image(row: 0, width: 3) + "\u{1b}[39m")
        let marks = try #require(TerminalImageMarks(viewport: image(row: 0, width: 3), row: 0, column: 1))
        #expect(marks.select(in: screen)?.clicked == 42)
    }
}
