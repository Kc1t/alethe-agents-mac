import AletheDocuments
import Foundation

public struct ChatFindMatch: Hashable, Sendable {
    public var messageId: String
    public var piece: String
    public var occurrence: Int

    public init(messageId: String, piece: String, occurrence: Int) {
        self.messageId = messageId
        self.piece = piece
        self.occurrence = occurrence
    }
}

public enum ChatFind {
    public static let maxMatches = 500

    public static func matches(in messages: [ChatMessage], query: String) -> [ChatFindMatch] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        var found: [ChatFindMatch] = []
        for message in messages {
            for piece in pieces(message) {
                let room = maxMatches - found.count
                guard room > 0 else { return found }
                let count = min(room, ranges(of: needle, in: AttributedString(piece)).count)
                found += (0..<count).map { ChatFindMatch(messageId: message.id, piece: piece, occurrence: $0) }
            }
        }
        return found
    }

    public static func pieces(_ message: ChatMessage) -> [String] {
        if case .user(let prompt) = message { return prompt.shell == nil ? [prompt.text] : [] }
        guard case .assistant(let reply) = message else { return [] }
        return reply.blocks.flatMap { block -> [String] in
            guard case .text(let text) = block else { return [] }
            return pieces(MarkdownBlocks.parse(text.text))
        }
    }

    public static func pieces(_ blocks: [MarkdownBlock]) -> [String] {
        blocks.flatMap(pieces(of:))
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

    private static func pieces(of block: MarkdownBlock) -> [String] {
        if case .heading(_, let text) = block { return [String(text.characters)] }
        if case .paragraph(let text) = block { return [String(text.characters)] }
        if case .code(_, let code) = block { return [code] }
        if case .html(let html) = block { return [html] }
        if case .quote(let blocks) = block { return pieces(blocks) }
        if case .list(_, _, let items) = block { return items.flatMap { pieces($0.blocks) } }
        guard case .table(let header, _, let rows) = block else { return [] }
        return (header + rows.flatMap(\.self)).map { String($0.characters) }
    }
}

public struct ChatFindProgress: Hashable, Sendable {
    public var query = ""
    public var index = 0

    public init() {}

    public func current(count: Int) -> Int? {
        count > 0 ? min(max(index, 0), count - 1) : nil
    }

    public mutating func step(_ delta: Int, count: Int) {
        guard let current = current(count: count) else { return }
        index = ((current + delta) % count + count) % count
    }

    public mutating func search(_ text: String) {
        query = text
        index = 0
    }
}
