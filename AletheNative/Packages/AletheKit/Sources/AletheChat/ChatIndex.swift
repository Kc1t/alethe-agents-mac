import Foundation

public struct ChatQueuedMessage: Codable, Hashable, Sendable {
    public var id: String
    public var text: String
    public var attachments: [ChatAttachment]

    public init(id: String, text: String, attachments: [ChatAttachment] = []) {
        self.id = id
        self.text = text
        self.attachments = attachments
    }
}

public struct ChatIndexEntry: Hashable, Sendable {
    public var conversation: ChatConversation
    public var messageCount: Int?

    public init(conversation: ChatConversation, messageCount: Int? = nil) {
        self.conversation = conversation
        self.messageCount = messageCount
    }
}

extension ChatIndexEntry: Codable {
    private enum CodingKeys: String, CodingKey { case messageCount }

    public init(from decoder: Decoder) throws {
        conversation = try ChatConversation(from: decoder)
        let count = try? decoder.container(keyedBy: CodingKeys.self).decodeIfPresent(Double.self, forKey: .messageCount)
        messageCount = count.flatMap { Int(exactly: $0) }
    }

    public func encode(to encoder: Encoder) throws {
        guard let messageCount else {
            try conversation.encode(to: encoder)
            return
        }
        try conversation.encodeFields(to: encoder)
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(messageCount, forKey: .messageCount)
    }
}

public struct ChatIndex: Hashable, Sendable {
    public static let currentVersion = 2

    public var version: Int
    public var entries: [ChatIndexEntry]
    public var queued: [String: [ChatQueuedMessage]]

    public init(entries: [ChatIndexEntry] = [], queued: [String: [ChatQueuedMessage]] = [:]) {
        self.version = Self.currentVersion
        self.entries = entries
        self.queued = queued
    }
}

extension ChatIndex: Codable {
    private enum CodingKeys: String, CodingKey { case version, conversations, queued }

    private struct Lenient<Value: Decodable>: Decodable {
        let value: Value?

        init(from decoder: Decoder) {
            value = try? Value(from: decoder)
        }
    }

    private typealias LenientQueue = Lenient<[Lenient<ChatQueuedMessage>]>

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let storedVersion = try? values.decodeIfPresent(Double.self, forKey: .version)
        version = storedVersion.flatMap { Int(exactly: $0) } ?? 1
        let decoded = try? values.decodeIfPresent([Lenient<ChatIndexEntry>].self, forKey: .conversations)
        entries = (decoded ?? []).compactMap(\.value)
        let ids = Set(entries.map(\.conversation.id))
        let raw = (try? values.decodeIfPresent([String: LenientQueue].self, forKey: .queued)) ?? [:]
        queued = raw.reduce(into: [:]) { result, item in
            let kept = (item.value.value ?? []).compactMap(\.value)
            if ids.contains(item.key), !kept.isEmpty { result[item.key] = kept }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(version, forKey: .version)
        try values.encode(entries, forKey: .conversations)
        let ids = Set(entries.map(\.conversation.id))
        let kept = queued.filter { ids.contains($0.key) && !$0.value.isEmpty }
        if !kept.isEmpty { try values.encode(kept, forKey: .queued) }
    }
}
