import Foundation

public struct ChatOutlineItem: Hashable, Sendable, Identifiable {
    public var id: String
    public var label: String
}

public enum ChatOutline {
    public static let minItems = 2
    public static let denseItems = 18
    public static let labelLength = 56
    public static let activeLine = 0.3

    public static func items(_ messages: [ChatMessage]) -> [ChatOutlineItem] {
        messages.compactMap { message in
            guard case .user(let prompt) = message, prompt.shell == nil,
                  !prompt.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return ChatOutlineItem(id: prompt.id, label: firstLine(prompt.text, limit: labelLength))
        }
    }

    public static func shows(_ items: [ChatOutlineItem]) -> Bool { items.count >= minItems }

    public static func active(_ items: [ChatOutlineItem], tops: [String: Double], height: Double) -> String? {
        let line = height * activeLine
        let reached = items.last { tops[$0.id].map { $0 <= line } ?? false }
        return (reached ?? items.first)?.id
    }

    public static func firstLine(_ text: String, limit: Int) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let line = trimmed.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init)
            ?? ""
        return line.count > limit ? String(line.prefix(max(limit - 1, 0))) + "…" : line
    }
}
