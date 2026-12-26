import AletheTerminal
import Foundation

extension ForceStopText {
    static var localized: ForceStopText {
        ForceStopText(notice: String(localized: "terminal.forceKilled"),
                      hint: String(localized: "terminal.forceStopHint"))
    }
}
