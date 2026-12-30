import AppKit
import SwiftUI

struct TerminalImageKeys: NSViewRepresentable {
    let move: (Int) -> Void
    let copy: () -> Void
    let close: () -> Void

    func makeNSView(context: Context) -> KeyView { KeyView() }

    func updateNSView(_ view: KeyView, context: Context) {
        view.actions = self
    }

    static func dismantleNSView(_ view: KeyView, coordinator: ()) { view.restoreFocus() }

    final class KeyView: NSView {
        var actions: TerminalImageKeys?
        private weak var previous: NSResponder?

        override var acceptsFirstResponder: Bool { true }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            previous = window.firstResponder
            window.makeFirstResponder(self)
        }

        func restoreFocus() {
            guard let window, window.firstResponder === self || window.firstResponder === window else { return }
            let view = previous as? NSView
            window.makeFirstResponder(view?.window === window ? view : nil)
        }

        override func keyDown(with event: NSEvent) {
            if event.keyCode == 53 {
                actions?.close()
            } else if event.keyCode == 123 {
                actions?.move(-1)
            } else if event.keyCode == 124 {
                actions?.move(1)
            }
        }

        @objc func copy(_ sender: Any?) { actions?.copy() }
    }
}
