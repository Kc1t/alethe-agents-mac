import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite struct ChatStoreTests {
    private let directory: URL

    init() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: "alethe-chat-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private var files: ChatFiles { ChatFiles(directory: directory) }

    private func json(_ url: URL) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: Data(contentsOf: url))
    }

    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    @Test func splitsAVersionOneStoreWithoutLosingMessages() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = #"""
        {"version":1,"conversations":[
          {"id":"abc_1","title":"One","messages":[{"role":"user","id":"u1","text":"a","at":1},{"id":"a1"}]},
          {"id":"empty","title":"Two","messages":[]},
          {"id":"../bad","title":"Three","messages":[{"role":"user","id":"u3","text":"c","at":3}]}]}
        """#
        try write(original, to: files.indexURL)
        let store = ChatStore(directory: directory)
        let index = try await store.loadIndex()
        #expect(index.version == 2)
        #expect(index.entries.map(\.messageCount) == [2, 0, nil])
        #expect(index.entries[2].conversation.messages.map(\.id) == ["u3"])
        let saved = try json(files.indexURL).objectValue?["conversations"]?.arrayValue ?? []
        #expect(saved.first?.objectValue?["messages"] == nil)
        #expect(saved.first?.objectValue?["messageCount"] == .number(2))
        #expect(try await store.loadMessages(of: "abc_1").map(\.id) == ["u1", "a1"])
        #expect(try await store.loadMessages(of: "empty").isEmpty)
        #expect(try json(files.backupURL) == JSONDecoder().decode(JSONValue.self, from: Data(original.utf8)))
        #expect(try await store.loadIndex() == index)
    }

    @Test func keepsMessageFilesAnOlderVersionLeftBehind() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ChatStore(directory: directory)
        try await store.saveMessages([.unknown(["id": .string("u1")])], of: "abc")
        try write(#"{"version":1,"conversations":[{"id":"abc","messages":[]}]}"#, to: files.indexURL)
        let index = try await store.loadIndex()
        #expect(index.entries.first?.messageCount == 1)
        #expect(try await store.loadMessages(of: "abc").count == 1)
    }

    @Test func savesAndDeletesOneConversationsMessages() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ChatStore(directory: directory)
        await #expect(throws: ChatStoreError.invalidID("../x")) { try await store.saveMessages([], of: "../x") }
        try await store.saveMessages([.unknown(["id": .string("m")])], of: "abc")
        #expect(try await store.loadMessages(of: "abc").map(\.id) == ["m"])
        try await store.deleteMessages(of: "abc")
        try await store.deleteMessages(of: "abc")
        #expect(try await store.loadMessages(of: "abc").isEmpty)
    }

    @Test func setsAnUnreadableStoreAside() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try write("{ broken", to: files.indexURL)
        let stamp = Date(timeIntervalSince1970: 1_766_700_000)
        let index = try await ChatStore(directory: directory, now: { stamp }).loadIndex()
        #expect(index.entries.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: files.indexURL.path))
        let aside = directory.appending(path: "chats.json.corrupt-1766700000000")
        #expect(FileManager.default.fileExists(atPath: aside.path))
    }

    @Test func setsAnUnreadableMessagesFileAside() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = try #require(files.messagesURL(for: "abc"))
        try write("[{ broken", to: url)
        let stamp = Date(timeIntervalSince1970: 1_766_700_000)
        #expect(try await ChatStore(directory: directory, now: { stamp }).loadMessages(of: "abc").isEmpty)
        let aside = files.messagesURL.appending(path: "abc.json.corrupt-1766700000000")
        #expect(FileManager.default.fileExists(atPath: aside.path))
    }

    @Test func aListThatIsNotAnObjectReadsAsEmpty() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try write("[]", to: files.indexURL)
        #expect(try await ChatStore(directory: directory).loadIndex().entries.isEmpty)
    }

    @Test func dropsQueuedMessagesOfUnknownConversations() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try write(#"""
        {"version":2,"conversations":[{"id":"a","messageCount":0}],
         "queued":{"a":[{"id":"q1","text":"next","attachments":[]},{"id":"bad"}],
           "gone":[{"id":"q2","text":"x","attachments":[]}],"odd":"not a list"}}
        """#, to: files.indexURL)
        let index = try await ChatStore(directory: directory).loadIndex()
        #expect(index.queued.keys.sorted() == ["a"])
        #expect(index.queued["a"]?.map(\.id) == ["q1"])
    }
}
