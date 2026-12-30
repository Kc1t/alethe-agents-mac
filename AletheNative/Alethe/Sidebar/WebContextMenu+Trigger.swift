import AletheDesign
import AppKit
import SwiftUI

final class WebMenuTriggerView: NSView {
    var content: (() -> AnyView)?
    var isOpen: Binding<Bool>?
    var aboveModal = false
    nonisolated(unsafe) static let registry = NSHashTable<WebMenuTriggerView>.weakObjects()

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { Self.registry.add(self) } else { Self.registry.remove(self) }
    }

    static func target(at point: NSPoint, in window: NSWindow, aboveModal: Bool) -> WebMenuTriggerView? {
        registry.allObjects.filter { trigger in
            guard trigger.window === window, !trigger.isHiddenOrHasHiddenAncestor,
                  trigger.aboveModal || !aboveModal else { return false }
            let local = trigger.convert(point, from: nil)
            return trigger.bounds.contains(local) && trigger.visibleRect.contains(local)
        }
        .min { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
    }
}

private struct WebMenuTrigger: NSViewRepresentable {
    let content: () -> AnyView
    func makeNSView(context: Context) -> WebMenuTriggerView { WebMenuTriggerView() }
    func updateNSView(_ view: WebMenuTriggerView, context: Context) {
        view.content = content
        view.isOpen = context.environment.webMenuIsOpen
        view.aboveModal = context.environment.webMenuAboveModal
    }
}

struct WebMenuMonitor: NSViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = MonitorView()
        context.coordinator.view = view
        context.coordinator.install()
        WebMenuHost.shared.layerView = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { WebMenuHost.shared.layerView = view }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) { coordinator.remove() }

    final class MonitorView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    @MainActor final class Coordinator {
        weak var view: NSView?
        private var monitor: Any?
        private var resign: NSObjectProtocol?

        func install() {
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown, .keyDown]) { [weak self] event in
                nonisolated(unsafe) let unsafeEvent = event
                let consumed = MainActor.assumeIsolated { self?.handle(unsafeEvent) ?? false }
                return consumed ? nil : event
            }
            resign = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification,
                                                            object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { WebMenuHost.shared.dismiss() }
            }
        }

        func remove() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            if let resign { NotificationCenter.default.removeObserver(resign) }
            monitor = nil
            resign = nil
        }

        private func handle(_ event: NSEvent) -> Bool {
            guard let view, let window = view.window, event.window === window else { return false }
            let host = WebMenuHost.shared
            if case .keyDown = event.type {
                guard let presentation = host.presentation else { return false }
                return presentation.capturesKeyboard ? key(event, host: host) : passThrough(event, host: host)
            } else if case .rightMouseDown = event.type {
                return rightClick(event, view: view, window: window, host: host)
            } else if event.type == .leftMouseDown && event.modifierFlags.contains(.control) {
                return rightClick(event, view: view, window: window, host: host)
            } else {
                SidebarNaming.shared.finish(before: event)
                return false
            }
        }

        private func rightClick(_ event: NSEvent, view: NSView, window: NSWindow, host: WebMenuHost) -> Bool {
            SidebarNaming.shared.finish(before: event)
            host.dismiss()
            guard let trigger = WebMenuTriggerView.target(at: event.locationInWindow, in: window,
                                                          aboveModal: host.isCovered),
                  let content = trigger.content else { return false }
            let point = view.convert(event.locationInWindow, from: nil)
            host.present(at: CGPoint(x: point.x, y: view.isFlipped ? point.y : view.bounds.height - point.y),
                         content: content())
            host.own(trigger.isOpen)
            return true
        }

        private func passThrough(_ event: NSEvent, host: WebMenuHost) -> Bool {
            guard !event.modifierFlags.contains(.command) else { return false }
            host.dismiss()
            return event.keyCode == 53
        }

        private func key(_ event: NSEvent, host: WebMenuHost) -> Bool {
            guard let root = host.session else { return false }
            let active = root.active
            if case 53 = event.keyCode {
                if let parent = active.parent { parent.openSubmenu = nil } else { host.dismiss() }
            } else if case 125 = event.keyCode {
                active.move(1)
            } else if case 126 = event.keyCode {
                active.move(-1)
            } else if case 48 = event.keyCode {
                active.move(event.modifierFlags.contains(.shift) ? -1 : 1)
            } else if event.keyCode == 36 || event.keyCode == 76 || event.keyCode == 49 {
                active.activateHighlighted()
            } else if case 124 = event.keyCode {
                if let entry = active.entries.first(where: { $0.id == active.highlighted && $0.opensSubmenu }) { entry.trigger() }
            } else if case 123 = event.keyCode {
                if let parent = active.parent { parent.openSubmenu = nil }
            } else {
                return false
            }
            return true
        }
    }
}

private struct WebContextMenuModifier<Menu: View>: ViewModifier {
    @ViewBuilder let menu: () -> Menu
    @Environment(\.metrics) private var metrics

    func body(content: Content) -> some View {
        if metrics.isWebInterface {
            content.background(WebMenuTrigger { AnyView(menu()) })
        } else {
            content.contextMenu { menu() }
        }
    }
}

extension View {
    func webContextMenu<Menu: View>(@ViewBuilder _ menu: @escaping () -> Menu) -> some View {
        modifier(WebContextMenuModifier(menu: menu))
    }
}

struct WebMenu<Content: View, Label: View>: View {
    @ViewBuilder let content: () -> Content
    @ViewBuilder let label: () -> Label
    var trailing = false
    var headerPinned: Bool?
    @Environment(\.metrics) private var metrics
    @Environment(\.webMenuIsOpen) private var isOpen
    @State private var frame: CGRect = .zero

    var body: some View {
        if metrics.isWebInterface {
            Button {
                WebMenuHost.shared.present(anchor: frame, trailing: trailing, content: AnyView(content()))
                WebMenuHost.shared.own(isOpen)
            } label: { label() }
            .webMenuButtonStyle(headerPinned)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
        } else {
            Menu(content: content, label: label)
        }
    }
}

extension Button {
    @ViewBuilder fileprivate func webMenuButtonStyle(_ headerPinned: Bool?) -> some View {
        if let headerPinned {
            buttonStyle(AletheTerminalHeaderActionStyle(pinned: headerPinned))
        } else {
            buttonStyle(.plain)
        }
    }
}
