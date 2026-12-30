import AppKit

@MainActor
final class TerminalImageNativeMenu: NSObject {
    private static var open: TerminalImageNativeMenu?
    private let environment: AppEnvironment
    private let gallery: TerminalImageGallery
    private var actions: [() -> Void] = []

    init(environment: AppEnvironment, gallery: TerminalImageGallery) {
        self.environment = environment
        self.gallery = gallery
    }

    func show(at point: CGPoint, in view: NSView) {
        let environment = environment
        let gallery = gallery
        let menu = NSMenu()
        add(menu, "terminal.image.fullscreen") { environment.terminalImages = gallery }
        add(menu, "terminal.link.browser") { environment.openImageInBrowser(gallery) }
        let more = NSMenu()
        add(more, "terminal.link.openInGrid") { environment.openImageInGrid(gallery) }
        add(more, "terminal.image.copy") { environment.copyImage(gallery) }
        add(more, "terminal.image.save") { environment.saveImage(gallery) }
        let item = NSMenuItem(title: String(localized: "terminal.image.more"), action: nil, keyEquivalent: "")
        item.submenu = more
        menu.addItem(item)
        Self.open = self
        menu.popUp(positioning: nil, at: view.convert(point, from: nil), in: view)
        Task { if Self.open === self { Self.open = nil } }
    }

    private func add(_ menu: NSMenu, _ key: String.LocalizationValue, action: @escaping () -> Void) {
        let item = NSMenuItem(title: String(localized: key), action: #selector(run(_:)), keyEquivalent: "")
        item.target = self
        item.tag = actions.count
        actions.append(action)
        menu.addItem(item)
    }

    @objc private func run(_ item: NSMenuItem) { actions[item.tag]() }
}
