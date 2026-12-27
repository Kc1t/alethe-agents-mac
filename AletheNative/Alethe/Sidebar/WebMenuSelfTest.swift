#if DEBUG
import AletheModel
import AletheTerminal
import AppKit

@MainActor
enum WebMenuSelfTest {
    nonisolated static var enabled: Bool { UserDefaults.standard.bool(forKey: "debug.menuSelfTest") }
    private static var report: [String] = []

    static func run(_ environment: AppEnvironment) async {
        try? await Task.sleep(for: .seconds(3))
        defer { write() }
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.frame.width > 700 }),
              let workspace = environment.workspace else {
            report.append("FAIL no window")
            return
        }
        check(!NSApp.isActive, "the app stays in the background")
        targets(window)
        terminals(window)
        await pins(workspace, window)
        await submenus(window)
        await modal(environment, window)
        check(!NSApp.isActive, "the app is still in the background")
    }

    private static func targets(_ window: NSWindow) {
        var wrong = 0, seen = 0
        for trigger in WebMenuTriggerView.registry.allObjects where trigger.window === window {
            let shown = trigger.bounds.intersection(trigger.visibleRect)
            guard shown.width > 8, shown.height > 8 else { continue }
            let point = trigger.convert(CGPoint(x: shown.minX + 6, y: shown.midY), to: nil)
            seen += 1
            guard let target = WebMenuTriggerView.target(at: point, in: window, aboveModal: false),
                  target.convert(target.bounds, to: nil).contains(point) else { wrong += 1; continue }
        }
        check(seen > 10 && wrong == 0, "every visible row and tab opens the menu under the pointer (\(seen))")
    }

    private static func terminals(_ window: NSWindow) {
        let found = descendants(window.contentView).compactMap { $0 as? TerminalPaneView }
        var wrong = 0
        for terminal in found {
            for x in [0.1, 0.5, 0.9] {
                for y in [0.1, 0.5, 0.9] {
                    let local = CGPoint(x: terminal.bounds.width * x, y: terminal.bounds.height * y)
                    let point = terminal.convert(local, to: nil)
                    if ImagePasteMonitor.terminal(at: point, in: window) !== terminal { wrong += 1 }
                }
            }
        }
        check(found.count > 2 && wrong == 0, "a right-click reaches the terminal under the pointer (\(found.count))")
        let stolen = tabFrames(window).filter {
            ImagePasteMonitor.terminal(at: CGPoint(x: $0.midX, y: $0.midY), in: window) != nil
        }
        check(stolen.isEmpty, "a right-click on a tab never reaches a terminal")
    }

    private static func descendants(_ view: NSView?) -> [NSView] {
        guard let view else { return [] }
        return [view] + view.subviews.flatMap { descendants($0) }
    }

    private static func pins(_ workspace: WorkspaceModel, _ window: NSWindow) async {
        for index in 0..<workspace.document.workspace.tabs.count {
            let tab = workspace.document.workspace.tabs[index]
            let name = workspace.document.label(of: tab)?.name ?? "?"
            await togglePin(tab.id, workspace, window, snapshotName: "pin-\(index)")
            check(pinned(workspace) == [tab.id], "right-click pins \(name) and nothing else")
            await togglePin(tab.id, workspace, window, snapshotName: "unpin-\(index)")
            check(pinned(workspace).isEmpty, "right-click unpins \(name)")
        }
    }

    private static func pinned(_ workspace: WorkspaceModel) -> [WorkspaceTabID] {
        workspace.document.workspace.tabs.filter(\.pinned).map(\.id)
    }

    private static func togglePin(_ id: WorkspaceTabID, _ workspace: WorkspaceModel, _ window: NSWindow,
                                  snapshotName: String) async {
        let frames = tabFrames(window)
        guard let index = workspace.document.workspace.tabs.firstIndex(where: { $0.id == id }),
              frames.indices.contains(index) else {
            check(false, "tab \(id) is on screen")
            return
        }
        await open(CGPoint(x: frames[index].minX + 20, y: frames[index].midY), window)
        snapshot(window, snapshotName)
        let entries = WebMenuHost.shared.session?.entries ?? []
        let expected = workspace.document.workspace.tabs[index].kind == .project ? 8 : 7
        check(entries.count == expected, "the tab menu has its \(expected) items")
        guard entries.count == expected else { return }
        entries[expected - 2].trigger()
        try? await Task.sleep(for: .milliseconds(250))
    }

    private static func submenus(_ window: NSWindow) async {
        let rows = sidebarFrames(window)
        check(!rows.isEmpty, "sidebar rows are on screen")
        guard let row = rows.first else { return }
        await open(CGPoint(x: row.midX, y: row.maxY - 10), window)
        let entries = WebMenuHost.shared.session?.entries ?? []
        check(entries.count > 8, "a project row opens the project menu (\(entries.count) items)")
        for (index, entry) in entries.enumerated() where entry.opensSubmenu {
            entry.trigger()
            try? await Task.sleep(for: .milliseconds(250))
            snapshot(window, "submenu-\(index)")
            let child = WebMenuHost.shared.session?.child
            let first = child?.entries.first(where: \.enabled)?.id
            check(first != nil && child?.highlighted == first, "submenu \(index) starts on its first item")
            guard let nested = child?.entries.last(where: { $0.opensSubmenu }) else { continue }
            nested.trigger()
            try? await Task.sleep(for: .milliseconds(250))
            snapshot(window, "submenu-\(index)-nested")
        }
        WebMenuHost.shared.dismiss()
    }

    private static func modal(_ environment: AppEnvironment, _ window: NSWindow) async {
        guard let tab = tabFrames(window).first, let row = sidebarFrames(window).last else { return }
        environment.editorRequest = .newProject(.ungrouped)
        try? await Task.sleep(for: .milliseconds(500))
        for point in [CGPoint(x: tab.midX, y: tab.midY), CGPoint(x: row.midX, y: row.midY)] {
            await open(point, window)
            check(WebMenuHost.shared.presentation == nil, "no menu opens behind a dialog")
        }
        environment.editorRequest = nil
        for _ in 0..<20 where WebMenuHost.shared.isCovered { try? await Task.sleep(for: .milliseconds(100)) }
        check(!WebMenuHost.shared.isCovered, "closing the dialog uncovers the window")
        await open(CGPoint(x: tab.midX, y: tab.midY), window)
        check(WebMenuHost.shared.presentation != nil, "menus work again after the dialog closes")
        WebMenuHost.shared.dismiss()
    }

    private static func frames(_ window: NSWindow, where matches: (CGRect) -> Bool) -> [CGRect] {
        WebMenuTriggerView.registry.allObjects.filter { $0.window === window }
            .map { $0.convert($0.bounds, to: nil) }.filter(matches)
    }

    private static func tabFrames(_ window: NSWindow) -> [CGRect] {
        let top = (window.contentView?.bounds.height ?? 0) - 40
        return frames(window) { $0.minY > top }.sorted { $0.minX < $1.minX }
    }

    private static func sidebarFrames(_ window: NSWindow) -> [CGRect] {
        frames(window) { $0.maxX < 300 && $0.height < 60 && $0.minY > 70 && $0.maxY < 600 }.sorted { $0.minY < $1.minY }
    }

    private static func open(_ point: CGPoint, _ window: NSWindow) async {
        for type in [NSEvent.EventType.rightMouseDown, .rightMouseUp] {
            guard let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, clickCount: 1, pressure: 1) else { continue }
            NSApp.sendEvent(event)
        }
        try? await Task.sleep(for: .milliseconds(250))
    }

    private static func check(_ passed: Bool, _ what: String) { report.append((passed ? "ok   " : "FAIL ") + what) }

    private static func snapshot(_ window: NSWindow, _ name: String) {
        guard let view = window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: root.appending(path: "menu-\(name).png"))
    }

    private static var root: URL {
        URL(filePath: UserDefaults.standard.string(forKey: "AletheDataRoot") ?? NSTemporaryDirectory())
    }

    private static func write() {
        try? Data((report.joined(separator: "\n") + "\n").utf8).write(to: root.appending(path: "menu-selftest.log"))
    }
}
#endif
