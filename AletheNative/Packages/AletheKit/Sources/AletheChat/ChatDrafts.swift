import AletheFoundation
import Foundation

public struct ChatDraft: Codable, Hashable, Sendable {
    public var text: String
    public var at: Double
}

public struct ChatDrafts: Hashable, Sendable {
    public static let storageKey = "chat-drafts"
    public static let saveDelay: Duration = .milliseconds(400)
    public static let maxCharacters = 20_000
    public static let maxDrafts = 50
    private static let newChat = "draft"

    public private(set) var entries: [String: ChatDraft] = [:]

    public init() {}

    public init(data: Data?) {
        let value = data.flatMap { try? JSONDecoder().decode(JSONValue.self, from: $0) }
        for (id, entry) in value?.objectValue ?? [:] {
            let fields = entry.objectValue ?? [:]
            guard let text = fields["text"]?.stringValue, !text.isEmpty,
                  let at = fields["at"]?.finiteNumber else { continue }
            entries[id] = ChatDraft(text: text, at: at)
        }
    }

    public static func draftId(_ composerKey: String) -> String {
        let conversation = composerKey.split(separator: ":", omittingEmptySubsequences: false).last.map(String.init)
        guard let conversation, !conversation.isEmpty, conversation != newChat else { return composerKey }
        return conversation
    }

    public func text(for composerKey: String) -> String {
        entries[Self.draftId(composerKey)]?.text ?? ""
    }

    @discardableResult
    public mutating func save(_ text: String, for composerKey: String, at now: Double) -> Bool {
        let id = Self.draftId(composerKey)
        guard !text.isEmpty else { return entries.removeValue(forKey: id) != nil }
        guard entries[id]?.text != text else { return false }
        entries[id] = ChatDraft(text: text, at: now)
        return true
    }

    @discardableResult
    public mutating func forget(_ conversationIds: some Sequence<String>) -> Bool {
        var changed = false
        for id in conversationIds where entries.removeValue(forKey: id) != nil { changed = true }
        return changed
    }

    public var kept: [String: ChatDraft] {
        let newest = entries.sorted { $0.value.at > $1.value.at }.prefix(Self.maxDrafts)
        return Dictionary(uniqueKeysWithValues: newest.map { id, draft in
            (id, ChatDraft(text: String(draft.text.prefix(Self.maxCharacters)), at: draft.at))
        })
    }

    public func encoded() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(kept)) ?? Data("{}".utf8)
    }
}
