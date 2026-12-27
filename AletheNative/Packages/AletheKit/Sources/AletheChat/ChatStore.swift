import AletheFoundation
import Foundation

public enum ChatStoreError: Error, Equatable {
    case invalidID(String)
}

public actor ChatStore {
    nonisolated public let files: ChatFiles
    private let now: @Sendable () -> Date

    public init(directory: URL, now: @escaping @Sendable () -> Date = { Date() }) {
        files = ChatFiles(directory: directory)
        self.now = now
    }

    public func loadIndex() throws -> ChatIndex {
        guard var data = try files.readValid(files.indexURL, now: now()) else { return ChatIndex() }
        if Self.version(of: data) < ChatIndex.currentVersion {
            data = try ChatVersionOneSplit(files: files, now: now()).split(data)
        }
        return (try? JSONDecoder().decode(ChatIndex.self, from: data)) ?? ChatIndex()
    }

    public func loadMessages(of id: String) throws -> [ChatMessage] {
        guard let url = files.messagesURL(for: id), let data = try files.readValid(url, now: now()) else { return [] }
        return try JSONDecoder().decode([ChatMessage].self, from: data)
    }

    public func saveIndex(_ index: ChatIndex) throws {
        try files.writeAtomically(try Self.encoder.encode(index), to: files.indexURL)
    }

    public func saveMessages(_ messages: [ChatMessage], of id: String) throws {
        guard let url = files.messagesURL(for: id) else { throw ChatStoreError.invalidID(id) }
        try files.writeAtomically(try Self.encoder.encode(messages), to: url)
    }

    @discardableResult
    public func deleteMessages(of id: String) throws -> Int {
        guard let url = files.messagesURL(for: id) else { throw ChatStoreError.invalidID(id) }
        let leftovers = ChatLeftovers(files: files)
        let named = (try? String(contentsOf: url, encoding: .utf8)).map(leftovers.attachmentsNamed(in:)) ?? []
        do {
            try FileManager.default.removeItem(at: url)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
        }
        return leftovers.forget(id, named: named)
    }

    public func write(_ plan: ChatSavePlan) throws {
        for conversation in plan.changed {
            try saveMessages(conversation.messages, of: conversation.id)
        }
        try saveIndex(plan.index)
        for id in plan.gone {
            try deleteMessages(of: id)
        }
    }

    @discardableResult
    public func sweepOldAttachments() -> Int {
        ChatLeftovers(files: files).sweep(now: now())
    }

    static func version(of data: Data) -> Int {
        let object = try? JSONDecoder().decode(JSONValue.self, from: data)
        guard case .number(let version) = object?.objectValue?["version"] else { return 1 }
        return Int(exactly: version) ?? 1
    }

    static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        return encoder
    }
}
