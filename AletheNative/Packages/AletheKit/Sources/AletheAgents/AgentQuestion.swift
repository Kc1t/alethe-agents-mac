import Foundation

public enum AgentQuestion {
    private static let dialogs = ["Enter to confirm", "trust this folder", "Quick safety check"].map(normalized)

    public static func isOpen(on screen: String) -> Bool {
        let text = normalized(screen)
        return dialogs.contains(where: text.contains) || showsMenu(screen) || showsButtons(screen)
    }

    private static func showsMenu(_ screen: String) -> Bool {
        guard screen.contains(/(?m)^\s*[│┃]?\s*[❯›>●]\s*\d+[.)]\s+/) else { return false }
        return screen.contains(/(?m)^\s*[│┃]?\s*[❯›>●]?\s*1[.)]\s+(?:Yes|Allow)\b/)
            || screen.contains(/(?i)\benter to select\b/)
    }

    private static func showsButtons(_ screen: String) -> Bool {
        screen.contains(/(?i)\bAllow once\b.*\b(?:Reject|Deny)\b/)
            || screen.contains(/(?i)\b(?:press enter to continue|enter confirm)\b/)
    }

    private static func normalized(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }
}

public struct OpenQuestions {
    static let printingAge = Duration.seconds(5)
    private static let drawingTime = Duration.seconds(1)

    private struct Reading {
        var readAt: ContinuousClock.Instant
        var isSettled: Bool
        var isOpen: Bool
    }

    private var known: [String: Reading] = [:]

    public init() {}

    public mutating func isOpen(
        in terminal: String, quietFor quiet: Duration, at now: ContinuousClock.Instant = .now, screen: () -> String?
    ) -> Bool {
        if let last = known[terminal] {
            let age = now - last.readAt
            let isSame = last.isSettled && quiet > age
            if isSame || quiet < Self.printingAge && age < Self.printingAge { return last.isOpen }
        }
        let isOpen = screen().map(AgentQuestion.isOpen) ?? false
        known[terminal] = Reading(readAt: now, isSettled: quiet >= Self.drawingTime, isOpen: isOpen)
        return isOpen
    }
}
