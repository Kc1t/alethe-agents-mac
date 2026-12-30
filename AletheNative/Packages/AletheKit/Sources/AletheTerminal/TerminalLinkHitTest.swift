import AletheDesign
import AppKit
import GhosttyTerminal

@MainActor
final class LinkHoverState {
    var grid: TerminalGridMetrics?
    var point: CGPoint?
    var refresh: Task<Void, Never>?
}

@MainActor
final class TerminalLinkHighlightView: NSView {
    var rectangles: [CGRect] = []
    var color: NSColor = .clear
    var thickness: CGFloat = 1

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func resetCursorRects() {
        for rect in rectangles { addCursorRect(rect, cursor: .pointingHand) }
    }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        for rect in rectangles {
            CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: thickness).fill()
        }
    }
}

extension TerminalPaneView {
    struct Cell {
        let row: Int
        let column: Int
        let size: CGSize
    }

    func cell(at point: CGPoint) -> Cell? {
        guard gridSize.columns > 0, gridSize.rows > 0 else { return nil }
        let local = terminalView.convert(point, from: nil)
        guard terminalView.bounds.contains(local) else { return nil }
        let scale = window?.backingScaleFactor ?? 1
        let width = linkHover.grid.map { CGFloat($0.cellWidthPixels) / scale }
            ?? terminalView.bounds.width / CGFloat(gridSize.columns)
        let height = linkHover.grid.map { CGFloat($0.cellHeightPixels) / scale }
            ?? terminalView.bounds.height / CGFloat(gridSize.rows)
        guard width > 0, height > 0 else { return nil }
        let topY = terminalView.isFlipped ? local.y : terminalView.bounds.height - local.y
        return Cell(row: Int(topY / height), column: Int(local.x / width), size: CGSize(width: width, height: height))
    }

    public func webLink(at point: CGPoint) -> (link: DetectedTerminalLink, rects: [CGRect])? {
        guard Self.inputMetrics()?.isWebInterface == true,
              let text = viewportText(), let cell = cell(at: point) else { return nil }
        let columns = Int(gridSize.columns)
        let rows = text.components(separatedBy: "\n")
        let cellWidth = cell.size.width
        let cellHeight = cell.size.height
        let row = cell.row
        guard rows.indices.contains(row) else { return nil }
        let buffer = rows.enumerated().map { index, text in
            TerminalLinks.Row(text, isWrapped: index > 0 && Self.cellWidth(of: rows[index - 1]) == columns)
        }
        guard let line = TerminalLinks.logicalLine(buffer, lineNumber: row + 1) else { return nil }
        let start = line.startLine - 1
        let logical = line.text
        let hitCell = (row - start) * columns + cell.column
        for link in TerminalLinks.detect(logical) {
            let string = logical as NSString
            let before = string.substring(to: link.index)
            let display = string.substring(with: NSRange(location: link.index, length: link.displayLength))
            let first = Self.cellWidth(of: before)
            let last = first + Self.cellWidth(of: display)
            guard hitCell >= first, hitCell < last else { continue }
            var rectangles: [CGRect] = []
            for offset in (first / columns)...((last - 1) / columns) {
                let left = max(first, offset * columns) - offset * columns
                let right = min(last, (offset + 1) * columns) - offset * columns
                let y = terminalView.isFlipped ? CGFloat(start + offset) * cellHeight
                    : terminalView.bounds.height - CGFloat(start + offset + 1) * cellHeight
                let rect = CGRect(x: CGFloat(left) * cellWidth, y: y,
                                  width: CGFloat(right - left) * cellWidth, height: cellHeight)
                rectangles.append(convert(rect, from: terminalView))
            }
            return (link, rectangles)
        }
        return nil
    }

    nonisolated static func cellWidth(of text: String) -> Int {
        text.reduce(0) { width, character in
            let scalar = character.unicodeScalars.first?.value ?? 0
            let wide = character.unicodeScalars.contains { $0.properties.isEmojiPresentation }
                || (0x1100...0x115f).contains(scalar) || (0x2e80...0xa4cf).contains(scalar)
                || (0xac00...0xd7a3).contains(scalar) || (0xf900...0xfaff).contains(scalar)
                || (0xff01...0xff60).contains(scalar) || (0x20000...0x3ffff).contains(scalar)
            return width + (wide ? 2 : 1)
        }
    }

    public func highlightWebLink(at point: CGPoint?) {
        guard Self.inputMetrics()?.isWebInterface == true else {
            linkHover.point = nil
            show(rectangles: [])
            return
        }
        linkHover.point = point
        let hit = point.flatMap { webLink(at: $0) }
        hoveredLink = hit?.link.target
        linkHighlight.frame = bounds
        show(rectangles: hit?.rects ?? [])
        if point != nil { keepLinkHighlightFresh() }
    }

    private func show(rectangles: [CGRect]) {
        guard linkHighlight.rectangles != rectangles else { return }
        linkHighlight.rectangles = rectangles
        linkHighlight.needsDisplay = true
        window?.invalidateCursorRects(for: linkHighlight)
    }

    private func keepLinkHighlightFresh() {
        guard linkHover.refresh == nil else { return }
        linkHover.refresh = Task { [weak self] in
            while let self, linkHover.point != nil, window != nil {
                try? await Task.sleep(for: .milliseconds(150))
                if let point = linkHover.point { highlightWebLink(at: point) }
            }
            self?.linkHover.refresh = nil
        }
    }
}
