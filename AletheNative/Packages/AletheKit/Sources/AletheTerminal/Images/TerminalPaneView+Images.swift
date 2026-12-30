import AppKit
import Foundation
import GhosttyTerminal

public struct TerminalImage: Sendable, Identifiable, Equatable {
    public let id: UInt32
    public let png: Data
}

public struct TerminalImageHit: Sendable, Equatable {
    public let images: [TerminalImage]
    public let index: Int
}

extension TerminalPaneView {
    public func isImage(at point: CGPoint) -> Bool { marks(at: point) != nil }

    public func images(at point: CGPoint) async -> TerminalImageHit? {
        guard let marks = marks(at: point), let scrollback, let dump = exportedScreen() else { return nil }
        return await Task.detached(priority: .userInitiated) {
            let text = try? String(contentsOf: dump, encoding: .utf8)
            ScreenExport.discard(dump)
            guard let text, let selection = marks.select(in: ColoredScreen(vt: text)) else { return nil }
            let stream = scrollback.contents()
            let images = selection.visible.compactMap { id in
                KittyImageStream.png(id, in: stream).map { TerminalImage(id: id, png: $0) }
            }
            guard let index = images.firstIndex(where: { $0.id == selection.clicked }) else { return nil }
            return TerminalImageHit(images: images, index: index)
        }.value
    }

    private func marks(at point: CGPoint) -> TerminalImageMarks? {
        guard let cell = cell(at: point), let text = viewportText(), TerminalImageMarks.areIn(text) else { return nil }
        return TerminalImageMarks(viewport: text, row: cell.row, column: cell.column)
    }

    private func exportedScreen() -> URL? {
        screenExport.run { terminalView.performBindingAction("write_screen_file:open,vt") }
    }
}

@MainActor
final class ScreenExport {
    private var isRunning = false
    private var file: URL?

    func run(_ export: () -> Bool) -> URL? {
        file = nil
        isRunning = true
        defer { isRunning = false }
        return export() ? file : nil
    }

    nonisolated static func discard(_ file: URL) {
        try? FileManager.default.removeItem(at: file)
        rmdir(file.deletingLastPathComponent().path)
    }

    func takes(_ path: String) -> Bool {
        if isRunning { file = URL(filePath: path) }
        return isRunning
    }
}
