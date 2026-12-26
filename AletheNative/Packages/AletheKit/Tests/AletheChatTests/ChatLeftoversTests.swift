import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite struct ChatLeftoversTests {
    private let directory: URL

    init() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: "alethe-chat-cleanup-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory.appending(path: ChatFiles.attachmentsFolder),
                                                withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: directory.appending(path: ChatFiles.messagesFolder),
                                                withIntermediateDirectories: true)
    }

    private var files: ChatFiles { ChatFiles(directory: directory) }

    private func attach(_ name: String) throws -> String {
        let url = files.attachmentsURL.appending(path: name)
        try Data("x".utf8).write(to: url)
        return url.path
    }

    private func attachments(_ paths: [String]) -> [ChatMessage] {
        let files = paths.map { ChatAttachment(path: $0, name: "a", size: 1, image: true) }
        return [.user(ChatUserMessage(id: "u", text: "", at: 0, attachments: files))]
    }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    @Test func deletingAChatRemovesItsScratchAndTheAttachmentsOnlyItNames() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ChatStore(directory: directory)
        let own = try attach("1-own.png"), shared = try attach("2-shared.png")
        _ = try attach("3-other.png")
        try await store.saveMessages(attachments([shared]), of: "other")
        try await store.saveMessages(attachments([own, shared]), of: "gone")
        try FileManager.default.createDirectory(at: files.scratchURL(for: "gone").appending(path: "work"),
                                                withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: files.scratchURL(for: "kept"), withIntermediateDirectories: true)

        #expect(try await store.deleteMessages(of: "gone") == 1)
        #expect(!exists(files.attachmentsURL.appending(path: "1-own.png")))
        #expect(exists(files.attachmentsURL.appending(path: "2-shared.png")))
        #expect(exists(files.attachmentsURL.appending(path: "3-other.png")))
        #expect(!exists(files.scratchURL(for: "gone")))
        #expect(exists(files.scratchURL(for: "kept")))
    }

    @Test func keepsAScratchFolderAnotherConversationWorksIn() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ChatStore(directory: directory)
        let scratch = files.scratchURL(for: "source")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let inside = ChatConversation(id: "inside", agent: .claude, title: "", cwd: scratch.appending(path: "sub").path,
                                      model: "", createdAt: 0)
        let exact = ChatConversation(id: "exact", agent: .claude, title: "", cwd: scratch.path, model: "", createdAt: 0)
        try await store.saveIndex(ChatIndex(entries: [ChatIndexEntry(conversation: inside, messageCount: 0)]))
        try await store.deleteMessages(of: "source")
        #expect(exists(scratch))
        try await store.saveIndex(ChatIndex(entries: [ChatIndexEntry(conversation: exact, messageCount: 0)]))
        try await store.deleteMessages(of: "source")
        #expect(exists(scratch))
        try await store.saveIndex(ChatIndex())
        try await store.deleteMessages(of: "source")
        #expect(!exists(scratch))
    }

    @Test func aNameInsideALongerNameIsNotNamed() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ChatStore(directory: directory)
        _ = try attach("1-a.png")
        let longer = files.attachmentsURL.appending(path: "21-a.png").path
        try await store.saveMessages(attachments([longer]), of: "c")
        #expect(try await store.deleteMessages(of: "c") == 0)
        #expect(exists(files.attachmentsURL.appending(path: "1-a.png")))
    }

    @Test func theSweepRemovesOnlyOldUnnamedAttachments() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let named = try attach("1-named.png")
        _ = try attach("2-unnamed.png")
        try await ChatStore(directory: directory).saveMessages(attachments([named]), of: "c")
        #expect(await ChatStore(directory: directory).sweepOldAttachments() == 0)
        let later = Date().addingTimeInterval(31 * 24 * 60 * 60)
        #expect(await ChatStore(directory: directory, now: { later }).sweepOldAttachments() == 1)
        #expect(exists(files.attachmentsURL.appending(path: "1-named.png")))
        #expect(!exists(files.attachmentsURL.appending(path: "2-unnamed.png")))
    }

    @Test func nothingIsRemovedWhenAChatCannotBeRead() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        _ = try attach("1-unnamed.png")
        try FileManager.default.createDirectory(at: files.indexURL, withIntermediateDirectories: true)
        let later = Date().addingTimeInterval(31 * 24 * 60 * 60)
        let store = ChatStore(directory: directory, now: { later })
        #expect(await store.sweepOldAttachments() == 0)
        try FileManager.default.createDirectory(at: files.messagesURL, withIntermediateDirectories: true)
        let unnamed = try attach("2-unnamed.png")
        try Data("[{\"path\":\"\(unnamed)\"}]".utf8).write(to: try #require(files.messagesURL(for: "gone")))
        #expect(try await store.deleteMessages(of: "gone") == 0)
        #expect(exists(files.attachmentsURL.appending(path: "1-unnamed.png")))
        #expect(exists(files.attachmentsURL.appending(path: "2-unnamed.png")))
    }
}
