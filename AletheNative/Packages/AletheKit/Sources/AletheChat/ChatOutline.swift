import Foundation

public struct ChatOutlineItem: Hashable, Sendable, Identifiable {
    public var id: String
    public var label: String
}

public enum ChatOutline {
    public static let minItems = 2
    public static let denseItems = 18
    public static let labelLength = 56

    public static func items(_ messages: [ChatMessage]) -> [ChatOutlineItem] {
        messages.compactMap { message in
            guard case .user(let prompt) = message, prompt.shell == nil,
                  !prompt.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return ChatOutlineItem(id: prompt.id, label: firstLine(prompt.text, limit: labelLength))
        }
    }

    public static func shows(_ items: [ChatOutlineItem]) -> Bool { items.count >= minItems }

    public static func active(_ items: [ChatOutlineItem], messages: [ChatMessage], visible: [String]) -> String? {
        let order = Dictionary(messages.enumerated().map { ($0.element.id, $0.offset) }) { first, _ in first }
        guard let top = visible.compactMap({ order[$0] }).min() else { return items.first?.id }
        let reached = items.last { (order[$0.id] ?? .max) <= top }
        return (reached ?? items.first)?.id
    }

    public static func firstLine(_ text: String, limit: Int) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let line = trimmed.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init)
            ?? ""
        return line.count > limit ? String(line.prefix(limit - 1)) + "…" : line
    }
}
