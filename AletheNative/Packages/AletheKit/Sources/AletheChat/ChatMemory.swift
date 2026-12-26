public struct ChatSavePlan: Hashable, Sendable {
    public var index: ChatIndex
    public var changed: [ChatConversation]
    public var gone: [String]
}

public struct ChatMemory: Sendable {
    private var onDisk: [String: Int] = [:]
    private var written: [String: [ChatMessage]] = [:]

    public init() {}

    public mutating func conversations(from index: ChatIndex) -> [ChatConversation] {
        index.entries.map { entry in
            guard entry.conversation.messages.isEmpty else { return entry.conversation }
            if let stored = entry.messageCount, stored >= 1 { onDisk[entry.conversation.id] = stored }
            return entry.conversation
        }
    }

    public func isOnDisk(_ id: String) -> Bool { onDisk[id] != nil }

    public func hasMessages(_ conversation: ChatConversation) -> Bool {
        !conversation.messages.isEmpty || isOnDisk(conversation.id)
    }

    public func idsToRead(shown: [String]) -> [String] {
        var seen = Set<String>()
        return shown.filter { isOnDisk($0) && seen.insert($0).inserted }
    }

    public mutating func withMessages(_ messages: [ChatMessage]?, of id: String,
                                      in conversations: [ChatConversation]) -> [ChatConversation]? {
        guard let messages, isOnDisk(id) else { return nil }
        onDisk[id] = nil
        written[id] = messages
        return conversations.map { conversation in
            guard conversation.id == id else { return conversation }
            var loaded = conversation
            loaded.messages = messages
            return loaded
        }
    }

    public mutating func withoutSavedMessages(_ conversations: [ChatConversation],
                                              inUse: Set<String>) -> [ChatConversation]? {
        var dropped = false
        let result = conversations.map { conversation in
            let id = conversation.id
            guard !conversation.messages.isEmpty, written[id] == conversation.messages, !inUse.contains(id) else {
                return conversation
            }
            dropped = true
            onDisk[id] = conversation.messages.count
            written[id] = nil
            var light = conversation
            light.messages = []
            return light
        }
        return dropped ? result : nil
    }

    public mutating func plan(_ conversations: [ChatConversation],
                              queued: [String: [ChatQueuedMessage]] = [:]) -> ChatSavePlan {
        let ids = Set(conversations.map(\.id))
        let gone = Set(written.keys).union(onDisk.keys).subtracting(ids).sorted()
        let changed = conversations.filter { conversation in
            let id = conversation.id
            return !isOnDisk(id) && ChatFiles.isFileSafe(id) && written[id] != conversation.messages
                && (!conversation.messages.isEmpty || written[id] != nil)
        }
        let index = ChatIndex(entries: conversations.map(entry), queued: queued)
        for id in gone {
            written[id] = nil
            onDisk[id] = nil
        }
        return ChatSavePlan(index: index, changed: changed, gone: gone)
    }

    public mutating func didWrite(_ plan: ChatSavePlan) {
        for conversation in plan.changed {
            written[conversation.id] = conversation.messages
        }
    }

    private func entry(_ conversation: ChatConversation) -> ChatIndexEntry {
        guard ChatFiles.isFileSafe(conversation.id) else { return ChatIndexEntry(conversation: conversation) }
        var light = conversation
        light.messages = []
        return ChatIndexEntry(conversation: light, messageCount: onDisk[conversation.id] ?? conversation.messages.count)
    }
}
