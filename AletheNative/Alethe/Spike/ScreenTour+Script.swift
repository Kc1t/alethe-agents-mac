#if DEBUG
import AppKit

extension ScreenTour {
    static func script(_ window: NSWindow) async -> Bool {
        let steps = (UserDefaults.standard.string(forKey: "debug.tourScript") ?? "").split(separator: ";")
        for (index, step) in steps.enumerated() {
            let parts = step.split(separator: " ", maxSplits: 1).map(String.init)
            await perform(parts[0], parts.count > 1 ? parts[1] : "", window)
            await shoot(window, String(format: "20-script-%02d-%@", index, parts[0]))
        }
        return !steps.isEmpty
    }

    private static func perform(_ verb: String, _ value: String, _ window: NSWindow) async {
        if verb == "type" {
            for letter in value { await key(String(letter), 0, window) }
        } else if verb == "key", let code = UInt16(value) {
            await key(code == 36 ? "\r" : code == 53 ? "\u{1b}" : "", code, window)
        } else if verb == "wait" {
            try? await Task.sleep(for: .seconds(Double(value) ?? 1))
        } else {
            let numbers = value.split(separator: ",").compactMap { Double($0) }
            guard numbers.count == 2 else { return }
            let point = CGPoint(x: numbers[0], y: (window.contentView?.bounds.height ?? 0) - numbers[1])
            if verb == "right" { await rightClick(point, window) }
            if verb == "click" { await click(point, window) }
            if verb == "hover" { await send([.mouseMoved], point, window) }
        }
    }

    private static func key(_ text: String, _ code: UInt16, _ window: NSWindow) async {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            guard let event = NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text,
                isARepeat: false, keyCode: code) else { continue }
            NSApp.sendEvent(event)
            try? await Task.sleep(for: .milliseconds(30))
        }
    }
}
#endif
