import AletheFoundation
import Foundation

struct ChatVersionOneSplit {
    let files: ChatFiles
    let now: Date

    func split(_ data: Data) throws -> Data {
        guard var store = try JSONDecoder().decode(JSONValue.self, from: data).objectValue else { return data }
        if let conversations = store["conversations"]?.arrayValue {
            store["conversations"] = .array(try conversations.map(moveMessages))
        }
        store["version"] = .number(Double(ChatIndex.currentVersion))
        if !FileManager.default.fileExists(atPath: files.backupURL.path) {
            try FileManager.default.copyItem(at: files.indexURL, to: files.backupURL)
        }
        let index = try ChatStore.encoder.encode(store)
        try files.writeAtomically(index, to: files.indexURL)
        return index
    }

    private func moveMessages(_ value: JSONValue) throws -> JSONValue {
        guard var conversation = value.objectValue,
              let url = files.messagesURL(for: conversation["id"]?.stringValue ?? "") else { return value }
        let messages = conversation.removeValue(forKey: "messages") ?? .array([])
        var stored = messages.arrayValue?.count ?? 0
        if stored >= 1 {
            try files.writeAtomically(try ChatStore.encoder.encode(messages), to: url)
        } else {
            stored = storedCount(at: url)
        }
        conversation["messageCount"] = .number(Double(stored))
        return .object(conversation)
    }

    private func storedCount(at url: URL) -> Int {
        guard let data = try? files.readValid(url, now: now) else { return 0 }
        return (try? JSONDecoder().decode([JSONValue].self, from: data))?.count ?? 0
    }
}
