import Foundation

public struct ChatMention: Hashable, Sendable {
    public var start: Int
    public var query: String

    public init(start: Int, query: String) {
        self.start = start
        self.query = query
    }
}

public struct ChatMentionEdit: Hashable, Sendable {
    public var text: String
    public var caret: Int
}

public enum ChatMentions {
    public static let resultLimit = 30

    public static func caret(at index: String.Index, in text: String) -> Int {
        index < text.endIndex ? index.utf16Offset(in: text) : text.utf16.count
    }

    public static func mention(in text: String, caret: Int) -> ChatMention? {
        let end = String.Index(utf16Offset: min(max(caret, 0), text.utf16.count), in: text)
        let before = text[..<end]
        guard let match = before.firstMatch(of: #/(?:^|\s)@([^\s@]*)$/#) else { return nil }
        let query = String(match.output.1)
        return ChatMention(start: before.utf16.count - query.utf16.count - 1, query: query)
    }

    public static func rank(_ files: [String], query: String, limit: Int = resultLimit) -> [String] {
        let needle = query.lowercased().replacing("\\", with: "/")
        guard !needle.isEmpty else { return Array(files.prefix(limit)) }
        let scored = files.enumerated().compactMap { index, file -> (rank: Int, entry: Int)? in
            score(file.lowercased(), needle).map { ($0, index) }
        }
        let ordered = scored.sorted { left, right in
            let leftFile = files[left.entry]
            let rightFile = files[right.entry]
            guard left.rank == right.rank else { return left.rank < right.rank }
            guard leftFile.count == rightFile.count else { return leftFile.count < rightFile.count }
            return left.entry < right.entry
        }
        return ordered.prefix(limit).map { files[$0.entry] }
    }

    public static func insert(_ file: String, at mention: ChatMention, in text: String, caret: Int) -> ChatMentionEdit {
        let inserted = "@\(file) "
        let utf16 = text.utf16
        let start = String.Index(utf16Offset: min(max(mention.start, 0), utf16.count), in: text)
        let end = String.Index(utf16Offset: min(max(caret, mention.start), utf16.count), in: text)
        let edited = String(text[..<start]) + inserted + String(text[end...])
        return ChatMentionEdit(text: edited, caret: mention.start + inserted.utf16.count)
    }

    private static func score(_ path: String, _ needle: String) -> Int? {
        let name = path.split(separator: "/", omittingEmptySubsequences: false).last.map(String.init) ?? path
        if name.hasPrefix(needle) { return 0 }
        if name.contains(needle) { return 1 }
        if path.contains(needle) { return 2 }
        return isSubsequence(needle, of: path) ? 3 : nil
    }

    private static func isSubsequence(_ needle: String, of haystack: String) -> Bool {
        var remaining = needle[...]
        for character in haystack where character == remaining.first {
            remaining = remaining.dropFirst()
            if remaining.isEmpty { return true }
        }
        return remaining.isEmpty
    }
}
