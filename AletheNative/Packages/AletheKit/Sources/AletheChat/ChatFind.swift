import Foundation

public enum ChatFind {
    public static let maxMatches = 500

    public static func matches(in messages: [ChatMessage], query: String) -> [String] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        var found: [String] = []
        for message in messages {
            for text in searchable(message) {
                let room = maxMatches - found.count
                guard room > 0 else { return found }
                found += Array(repeating: message.id, count: min(room, count(of: needle, in: text)))
            }
        }
        return found
    }

    public static func searchable(_ message: ChatMessage) -> [String] {
        if case .user(let prompt) = message { return [prompt.text] }
        guard case .assistant(let reply) = message else { return [] }
        return reply.blocks.flatMap(searchable)
    }

    public static func count(of needle: String, in text: String) -> Int {
        var total = 0
        var rest = text.startIndex..<text.endIndex
        while let found = text.range(of: needle, options: .caseInsensitive, range: rest, locale: .current) {
            total += 1
            rest = found.upperBound..<text.endIndex
        }
        return total
    }

    public static func ranges(of query: String, in text: AttributedString) -> [Range<AttributedString.Index>] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        var found: [Range<AttributedString.Index>] = []
        var start = text.startIndex
        while found.count < maxMatches,
              let range = text[start...].range(of: needle, options: .caseInsensitive, locale: .current) {
            found.append(range)
            start = range.upperBound
        }
        return found
    }

    private static func searchable(_ block: ChatBlock) -> [String] {
        if case .text(let text) = block { return [text.text] }
        if case .plan(let plan) = block { return plan.steps.map(\.text) }
        if case .notice(let notice) = block { return [notice.notice] }
        return []
    }
}

public struct ChatFindProgress: Hashable, Sendable {
    public var query = ""
    public var index = 0

    public init() {}

    public func current(in matches: [String]) -> Int? {
        matches.isEmpty ? nil : min(index, matches.count - 1)
    }

    public mutating func step(_ delta: Int, in matches: [String]) {
        guard let current = current(in: matches) else { return }
        index = (current + delta + matches.count) % matches.count
    }

    public mutating func search(_ text: String) {
        query = text
        index = 0
    }
}
