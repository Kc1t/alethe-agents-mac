import AppKit
import SwiftUI

struct WebModalEscapeHandler: NSViewRepresentable {
    let action: () -> Void
    func makeNSView(context: Context) -> WebModalEscapeView { WebModalEscapeView(action: action) }
    func updateNSView(_ view: WebModalEscapeView, context: Context) { view.action = action }
    static func dismantleNSView(_ view: WebModalEscapeView, coordinator: ()) {
        view.stop()
        view.focus.giveBack()
    }
}

@MainActor
final class WebModalEscapeView: NSView {
    private struct Layer { weak var view: WebModalEscapeView? }
    private static var layers: [Layer] = []
    private var monitor: Any?
    let focus = ReturningFocus()
    var action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stop()
        guard window != nil else { return }
        Self.layers.append(Layer(view: self))
        focus.remember(in: window)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.window, event.keyCode == 53,
                  Self.layers.compactMap(\.view).last === self else { return event }
            self.action()
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        Self.layers.removeAll { $0.view == nil || $0.view === self }
    }
}
