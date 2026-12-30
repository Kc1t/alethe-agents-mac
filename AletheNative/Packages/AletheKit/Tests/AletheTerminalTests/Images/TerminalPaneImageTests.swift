import AletheDesign
@testable import AletheTerminal
import AppKit
import Foundation
import Testing

@MainActor
@Suite(.serialized) struct TerminalPaneImageTests {
    private static let marks = ["\u{0305}", "\u{030D}", "\u{030E}", "\u{0310}", "\u{0312}", "\u{033D}"]

    private static func png(red: CGFloat, blue: CGFloat) throws -> Data {
        let color = NSColor(deviceRed: red, green: 0, blue: blue, alpha: 1)
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 40, pixelsHigh: 20, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        for x in 0..<40 { for y in 0..<20 { bitmap.setColor(color, atX: x, y: y) } }
        return try #require(bitmap.representation(using: .png, properties: [:]))
    }

    private static func drawn(_ id: Int, _ png: Data, column: Int) -> String {
        let color = "\u{1b}[38;2;\(id >> 16);\(id >> 8 & 0xff);\(id & 0xff)m"
        let rows = (0..<3).map { row in
            "\u{1b}[\(row + 3);\(column)H\(color)"
                + (0..<6).map { "\u{10EEEE}" + marks[row] + marks[$0] }.joined() + "\u{1b}[39m"
        }.joined()
        return "\u{1b}_Ga=T,U=1,q=2,f=100,i=\(id),c=6,r=3,p=1;\(png.base64EncodedString())\u{1b}\\" + rows
    }

    private func pump(_ seconds: Double) async {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func aRealTerminalNamesTheClickedImage() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "alethe-image-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let red = try Self.png(red: 1, blue: 0), blue = try Self.png(red: 0, blue: 1)
        let output = folder.appending(path: "output")
        let text = "\u{1b}[2J\u{1b}[HRead 2 files" + Self.drawn(2_754_732, red, column: 4)
            + Self.drawn(13_943_094, blue, column: 14) + "\u{1b}[8;1Hdone"
        try text.write(to: output, atomically: true, encoding: .utf8)
        let pane = try TerminalPaneView(
            launch: PTYLaunch(executable: "/bin/sh", arguments: ["sh", "-c", "sleep 0.5; cat '\(output.path)'; sleep 30"],
                              environment: ["PATH": "/usr/bin:/bin"], workingDirectory: nil,
                              size: PTYSize(columns: 80, rows: 24)),
            theme: ThemeCatalog.builtin.defaultTheme,
            scrollback: ScrollbackFile(url: folder.appending(path: "tab.bin")))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        pane.frame = CGRect(x: 0, y: 0, width: 800, height: 600)
        window.contentView?.addSubview(pane)
        window.orderBack(nil)
        defer { window.close() }
        var opened: [String] = []
        pane.onOpenLink = { opened.append($0) }
        await pump(2)

        func point(row: Int, column: Int) -> CGPoint {
            let size = CGSize(width: pane.terminalView.bounds.width / CGFloat(pane.gridSize.columns),
                              height: pane.terminalView.bounds.height / CGFloat(pane.gridSize.rows))
            let y = (CGFloat(row) + 0.5) * size.height
            let local = CGPoint(x: (CGFloat(column) + 0.5) * size.width,
                                y: pane.terminalView.isFlipped ? y : pane.terminalView.bounds.height - y)
            return pane.terminalView.convert(local, to: nil)
        }
        let left = try #require(await pane.images(at: point(row: 3, column: 4)))
        #expect(left.images.map(\.id) == [2_754_732, 13_943_094])
        #expect(left.images[left.index].png == red)
        let right = try #require(await pane.images(at: point(row: 4, column: 16)))
        #expect(right.images[right.index].png == blue)
        #expect(!pane.isImage(at: point(row: 0, column: 2)))
        #expect(await pane.images(at: point(row: 0, column: 2)) == nil)
        #expect(opened.isEmpty)
    }
}
