import AletheDesign
import SwiftUI

struct WebIcon: View {
    private let symbol: String
    private let lucide: String?
    private var size: CGFloat?
    private var fills = false
    @Environment(\.metrics) private var metrics

    init(_ symbol: String, lucide: String? = nil) {
        self.symbol = symbol
        self.lucide = lucide ?? Self.lucide[symbol]
    }

    @ViewBuilder var body: some View {
        if let size {
            if metrics.isWebInterface {
                image.resizable().scaledToFit()
                    .frame(width: metrics.size(size), height: metrics.size(size))
            } else { image }
        } else if fills {
            image.resizable()
        } else { image }
    }

    private var image: Image {
        guard metrics.isWebInterface, let lucide else { return Image(systemName: symbol) }
        return Image("Lucide/" + lucide)
    }

    func webProfileSized(_ size: CGFloat) -> WebIcon {
        var icon = self
        icon.size = size
        return icon
    }

    func resizable() -> WebIcon {
        var icon = self
        icon.fills = true
        return icon
    }

    private static let lucide = [
        "folder": "folder",
        "folder.fill": "folder-open",
        "xmark": "x",
        "plus": "plus",
        "trash": "trash-2",
        "arrow.clockwise": "rotate-cw",
        "chevron.down": "chevron-down",
        "chevron.up": "chevron-up",
        "chevron.right": "chevron-right",
        "chevron.left": "chevron-left",
        "checkmark": "check",
        "folder.badge.plus": "folder-plus",
        "terminal": "square-terminal",
        "magnifyingglass": "search",
        "exclamationmark.triangle": "triangle-alert",
        "exclamationmark.triangle.fill": "triangle-alert",
        "pencil": "pencil",
        "square.grid.2x2": "layout-grid",
        "archivebox": "archive",
        "ellipsis": "ellipsis",
        "eye": "eye",
        "eye.slash": "eye-off",
        "checkmark.circle": "circle-check",
        "checkmark.circle.fill": "circle-check",
        "arrow.triangle.2.circlepath": "refresh-cw",
        "sidebar.right": "panel-right",
        "sidebar.left": "panel-left",
        "minus": "minus",
        "arrow.up.right.square": "external-link",
        "arrow.up.forward.square": "external-link",
        "arrow.up.forward.app": "external-link",
        "arrow.triangle.branch": "git-branch",
        "point.3.connected.trianglepath.dotted": "workflow",
        "flowchart": "workflow",
        "rectangle.3.group": "workflow",
        "photo": "image",
        "doc.text": "file-text",
        "doc.plaintext": "file-text",
        "doc": "file",
        "arrow.counterclockwise": "rotate-ccw",
        "power": "power",
        "puzzlepiece.extension": "puzzle",
        "gearshape": "settings",
        "cpu": "cpu",
        "bot": "bot",
        "blocks": "blocks",
        "arrow.up.left.and.arrow.down.right": "maximize-2",
        "arrow.down.right.and.arrow.up.left": "minimize-2",
        "arrow.triangle.pull": "git-pull-request",
        "arrow.triangle.merge": "git-merge",
        "arrow.right": "arrow-right",
        "arrow.left": "arrow-left",
        "arrow.up": "arrow-up",
        "arrow.down": "arrow-down",
        "arrow.up.right": "arrow-up-right",
        "sparkles": "sparkles",
        "mic": "mic",
        "globe": "earth",
        "chevron.left.forwardslash.chevron.right": "code",
        "bubble.left.and.bubble.right": "messages-square",
        "slider.horizontal.3": "sliders-horizontal",
        "powerplug": "plug",
        "person": "user",
        "person.2": "users",
        "person.crop.circle": "circle-user",
        "lock": "lock",
        "lock.fill": "lock",
        "list.bullet.rectangle": "list",
        "list.bullet.clipboard": "clipboard-list",
        "doc.on.doc": "copy",
        "square.on.square": "copy",
        "plus.square.on.square": "copy-plus",
        "arrow.down.to.line": "download",
        "arrow.up.to.line": "upload",
        "square.and.arrow.up": "upload",
        "square.and.arrow.down": "download",
        "square.3.layers.3d": "layers",
        "square.stack.3d.up": "layers",
        "rectangle.split.2x2": "panels-top-left",
        "rectangle.topthird.inset.filled": "panel-top-open",
        "rectangle.split.1x2": "panel-top",
        "plusminus": "diff",
        "iphone": "smartphone",
        "iphone.radiowaves.left.and.right": "smartphone-nfc",
        "house": "house",
        "clock": "clock",
        "clock.arrow.circlepath": "history",
        "checkmark.shield": "shield-check",
        "shield.lefthalf.filled": "shield-check",
        "exclamationmark.shield": "shield-alert",
        "arrow.uturn.backward": "undo-2",
        "arrow.up.circle": "circle-arrow-up",
        "waveform.path.ecg": "activity",
        "stop": "square",
        "pause": "pause",
        "pause.circle": "circle-pause",
        "newspaper": "newspaper",
        "music.note": "music",
        "minus.circle": "circle-minus",
        "memorychip": "memory-stick",
        "link": "link",
        "info.circle": "info",
        "command": "command",
        "checklist": "list-todo",
        "bell": "bell",
        "bell.badge": "bell-dot",
        "text.alignleft": "align-left",
        "square.grid.3x3": "grid-3x3",
        "scissors": "scissors",
        "play": "play",
        "paperplane": "send",
        "paperclip": "paperclip",
        "paintpalette": "palette",
        "macwindow": "app-window",
        "flame": "flame",
        "flame.fill": "flame",
        "books.vertical": "library",
        "book": "book",
        "wrench.and.screwdriver": "wrench",
        "sun.max": "sun",
        "moon": "moon",
        "moon.zzz": "moon",
        "testtube.2": "test-tube",
        "rectangle.portrait.and.arrow.right": "log-out",
        "pin": "pin",
        "pin.fill": "pin",
        "pin.slash": "pin-off",
        "line.3.horizontal": "menu",
        "lightbulb": "lightbulb",
        "key": "key",
        "heart": "heart",
        "square.and.pencil": "square-pen",
        "gauge.with.dots.needle.33percent": "gauge",
        "gauge.medium": "gauge",
        "questionmark.circle": "circle-help",
        "network": "wifi",
        "desktopcomputer": "monitor",
        "shippingbox": "package",
        "tag": "tag",
        "rectangle": "square",
        "ellipsis.circle": "ellipsis",
        "bolt": "zap",
        "graduationcap": "graduation-cap",
        "building.2": "building-2",
        "chart.bar": "chart-column",
        "arrow.left.arrow.right": "arrow-right-left",
        "arrow.2.squarepath": "replace",
        "arrow.right.to.line": "move-right",
        "doc.zipper": "file-archive",
        "scroll": "scroll-text",
        "antenna.radiowaves.left.and.right": "network",
        "square.arrowtriangle.4.outward": "expand",
        "circle.grid.2x3.fill": "grip-vertical",
        "checkmark.square": "list-todo",
        "rectangle.leadinghalf.inset.filled": "panel-left",
        "rectangle.trailinghalf.inset.filled": "panels-top-left",
        "square.grid.3x3.fill": "grid-3x3",
        "brain": "brain",
    ]
}
