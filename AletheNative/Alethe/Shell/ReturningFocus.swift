import AppKit

@MainActor
final class ReturningFocus {
    private weak var window: NSWindow?
    private weak var previous: NSView?

    func remember(in window: NSWindow?) {
        self.window = window
        let editor = window?.firstResponder as? NSTextView
        previous = editor?.isFieldEditor == true ? editor?.delegate as? NSView : window?.firstResponder as? NSView
    }

    func giveBack(leaving: Bool = false) {
        guard let window, let previous else { return }
        Task {
            guard leaving || window.firstResponder === window, previous.window === window else { return }
            window.makeFirstResponder(previous)
        }
    }
}
