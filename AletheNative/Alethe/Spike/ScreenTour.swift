#if DEBUG
import AletheModel
import AppKit

@MainActor
enum ScreenTour {
    nonisolated static var enabled: Bool { UserDefaults.standard.bool(forKey: "debug.screenTour") }

    static func run(_ environment: AppEnvironment) async {
        try? await Task.sleep(for: .seconds(4))
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.frame.width > 700 }) else { return }
        window.setContentSize(NSSize(width: 1281, height: 799))
        try? await Task.sleep(for: .seconds(1))
        if UserDefaults.standard.bool(forKey: "debug.tourWelcome") {
            await welcome(environment, window)
            exit(0)
        }
        if UserDefaults.standard.bool(forKey: "debug.tourHome") {
            await homeWindows(environment, window)
            exit(0)
        }
        await shoot(window, "01-workspace")
        await menus(window)
        await dialogs(environment, window)
        await home(environment, window)
        await settings()
        exit(0)
    }

    private static func menus(_ window: NSWindow) async {
        let triggers = WebMenuTriggerView.registry.allObjects.filter { $0.window === window }
            .map { $0.convert($0.bounds, to: nil) }.filter { $0.height > 0 && $0.height < 60 }
        let top = (window.contentView?.bounds.height ?? 0) - 40
        let rows = triggers.filter { $0.maxX < 320 && $0.minY < top }.sorted { $0.maxY > $1.maxY }
        for (index, row) in rows.enumerated() {
            await rightClick(CGPoint(x: row.minX + 60, y: row.minY + 12), window)
            await shoot(window, String(format: "02-row-%02d", index))
            WebMenuHost.shared.dismiss()
        }
        let tabs = triggers.filter { $0.minY > top }.sorted { $0.minX < $1.minX }
        for (index, tab) in tabs.enumerated() {
            await rightClick(CGPoint(x: tab.minX + 20, y: tab.midY), window)
            await shoot(window, "03-tab-\(index)")
            WebMenuHost.shared.dismiss()
        }
        for point in points("debug.tourClicks") {
            let flipped = CGPoint(x: point.x, y: (window.contentView?.bounds.height ?? 0) - point.y)
            await click(flipped, window)
            await shoot(window, "04-click-\(Int(point.x))-\(Int(point.y))")
            await click(flipped, window)
            WebMenuHost.shared.dismiss()
        }
    }

    private static func dialogs(_ environment: AppEnvironment, _ window: NSWindow) async {
        let project = environment.workspace?.document.workspace.selectedProjectID
        for (name, request) in [("terminal", EditorRequest.newTerminal(project)), ("project", .newProject(.ungrouped)),
                                ("find", .findJump), ("group", .newGroup(parent: nil))] {
            environment.editorRequest = request
            try? await Task.sleep(for: .milliseconds(600))
            await shoot(window, "08-dialog-\(name)")
            environment.editorRequest = nil
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    private static func welcome(_ environment: AppEnvironment, _ window: NSWindow) async {
        let height = window.contentView?.bounds.height ?? 0
        for home in [true, false] {
            let name = home ? "home" : "workspace"
            environment.showingHome = home
            try? await Task.sleep(for: .seconds(1))
            environment.editorRequest = .welcome(WelcomeBack(day: 73, updatedFrom: "0.1.0"))
            await shoot(window, "11-welcome-\(name)")
            for point in points("debug.tourClicks") {
                await click(CGPoint(x: point.x, y: height - point.y), window)
            }
            await shoot(window, "11-welcome-\(name)-started")
            environment.editorRequest = nil
        }
    }

    private static func home(_ environment: AppEnvironment, _ window: NSWindow) async {
        environment.showingHome = true
        try? await Task.sleep(for: .seconds(2))
        await shoot(window, "09-home")
        window.setContentSize(NSSize(width: 1700, height: 950))
        try? await Task.sleep(for: .seconds(2))
        await shoot(window, "09-home-wide")
        window.setContentSize(NSSize(width: 1281, height: 799))
        try? await Task.sleep(for: .seconds(1))
        if let scroll = scrollViews(window.contentView).max(by: { area($0) < area($1) }),
           let document = scroll.documentView {
            let bottom = max(0, document.bounds.height - scroll.contentView.bounds.height)
            scroll.contentView.scroll(to: NSPoint(x: 0, y: document.isFlipped ? bottom : 0))
            scroll.reflectScrolledClipView(scroll.contentView)
            await shoot(window, "09-home-bottom")
        }
        NotificationCenter.default.post(name: .aletheOpenTitleBarNews, object: nil)
        try? await Task.sleep(for: .seconds(2))
        await shoot(window, "09-home-news")
    }

    private static func homeWindows(_ environment: AppEnvironment, _ window: NSWindow) async {
        environment.showingHome = true
        try? await Task.sleep(for: .seconds(2))
        await shoot(window, "12-home")
        let height = window.contentView?.bounds.height ?? 0
        for (index, point) in points("debug.tourClicks").enumerated() {
            let target = window.attachedSheet ?? window
            let base = target === window ? height : target.contentView?.bounds.height ?? 0
            await click(CGPoint(x: point.x, y: base - point.y), target)
            try? await Task.sleep(for: .milliseconds(700))
            await shoot(window.attachedSheet ?? window, "12-home-\(index)")
            let keepsSheet = UserDefaults.standard.bool(forKey: "debug.tourKeep")
            guard !keepsSheet, let sheet = window.attachedSheet else { continue }
            window.endSheet(sheet)
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    private static func area(_ view: NSView) -> CGFloat { view.bounds.width * view.bounds.height }

    private static func scrollViews(_ view: NSView?) -> [NSScrollView] {
        guard let view else { return [] }
        return ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollViews)
    }

    private static func settings() async {
        NotificationCenter.default.post(name: .aletheTourSettings, object: nil)
        try? await Task.sleep(for: .seconds(2))
        guard let window = NSApp.windows.first(where: {
            $0.isVisible && $0.identifier?.rawValue.contains("ettings") == true
        }) else {
            return
        }
        let height = window.contentView?.bounds.height ?? 0
        await shoot(window, "10-settings-00")
        for (index, point) in points("debug.tourSettings").enumerated() {
            await click(CGPoint(x: point.x, y: height - point.y), window)
            await shoot(window, String(format: "10-settings-%02d", index + 1))
        }
    }

    private static func points(_ key: String) -> [CGPoint] {
        (UserDefaults.standard.string(forKey: key) ?? "").split(separator: ";").compactMap { pair in
            let parts = pair.split(separator: ",").compactMap { Double($0) }
            return parts.count == 2 ? CGPoint(x: parts[0], y: parts[1]) : nil
        }
    }

    private static func click(_ point: CGPoint, _ window: NSWindow) async {
        await send([.leftMouseDown, .leftMouseUp], point, window)
    }

    private static func rightClick(_ point: CGPoint, _ window: NSWindow) async {
        await send([.rightMouseDown, .rightMouseUp], point, window)
    }

    private static func send(_ types: [NSEvent.EventType], _ point: CGPoint, _ window: NSWindow) async {
        for type in types {
            guard let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, clickCount: 1, pressure: 1) else { continue }
            NSApp.sendEvent(event)
            try? await Task.sleep(for: .milliseconds(40))
        }
    }

    private typealias WindowImage = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?

    private static func capture(_ window: NSWindow) -> NSBitmapImageRep? {
        if let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"),
           let image = unsafeBitCast(symbol, to: WindowImage.self)(.null, 8, UInt32(window.windowNumber), 1) {
            return NSBitmapImageRep(cgImage: image.takeRetainedValue())
        }
        guard let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            return nil
        }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep
    }

    private static func shoot(_ window: NSWindow, _ name: String) async {
        try? await Task.sleep(for: .milliseconds(450))
        guard let rep = capture(window) else { return }
        let root = URL(filePath: UserDefaults.standard.string(forKey: "AletheDataRoot") ?? NSTemporaryDirectory())
        try? rep.representation(using: .png, properties: [:])?.write(to: root.appending(path: "tour-\(name).png"))
    }
}

extension Notification.Name {
    static let aletheTourSettings = Notification.Name("alethe.tourSettings")
}
#endif
