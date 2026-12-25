import AletheModel
import AletheTerminal
import AppKit

@MainActor
final class TerminalStage {
    private static let size = NSSize(width: 1_100, height: 720)
    private static let sweepInterval: Duration = .seconds(5)
    private static let awaitInterval: Duration = .seconds(1)

    private lazy var window: NSWindow = {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isExcludedFromWindowsMenu = true
        return window
    }()
    private var guests: [TabID: TerminalPaneView] = [:]
    private var awaited: Set<TabID> = []
    private var sweeping: Task<Void, Never>?

    func present(_ tab: TabID, from terminals: TerminalRegistry) {
        if terminals.preparing.contains(tab) { awaited.insert(tab) } else { host(tab, from: terminals) }
        guard sweeping == nil else { return }
        sweeping = Task { [weak self, weak terminals] in
            while let self, let terminals, !self.guests.isEmpty || !self.awaited.isEmpty {
                self.sweep(terminals)
                try? await Task.sleep(for: self.awaited.isEmpty ? Self.sweepInterval : Self.awaitInterval)
            }
            self?.sweeping = nil
        }
    }

    func dismiss(_ view: TerminalPaneView?) {
        guard let view, view.window === window else { return }
        view.removeFromSuperview()
    }

    private func host(_ tab: TabID, from terminals: TerminalRegistry) {
        guard let view = terminals.view(for: tab), view.window == nil, let content = window.contentView else { return }
        view.frame = content.bounds
        content.addSubview(view)
        view.syncSurfaceSize()
        guests[tab] = view
    }

    private func sweep(_ terminals: TerminalRegistry) {
        let ready = awaited.filter { !terminals.preparing.contains($0) }
        awaited.subtract(ready)
        for tab in ready { host(tab, from: terminals) }
        for (tab, view) in guests where view.window !== window || terminals.view(for: tab) !== view {
            dismiss(view)
            guests.removeValue(forKey: tab)
        }
    }
}
