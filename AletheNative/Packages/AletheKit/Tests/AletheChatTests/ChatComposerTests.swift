@testable import AletheChat
import Foundation
import Testing

@Suite("Chat message field")
struct ChatComposerTests {
    private static let files = [
        "src/components/ChatView/ChatPane.tsx", "src/main.ts", "docs/main-notes.md", "README.md",
    ]

    @Test func findsTheMentionUnderTheCaret() {
        #expect(ChatMentions.mention(in: "look at @src/ma", caret: 15) == ChatMention(start: 8, query: "src/ma"))
        #expect(ChatMentions.mention(in: "@", caret: 1) == ChatMention(start: 0, query: ""))
        #expect(ChatMentions.mention(in: "mail me@host.com", caret: 16) == nil)
        #expect(ChatMentions.mention(in: "@src/main.ts done", caret: 17) == nil)
    }

    @Test func theCaretStaysInsideTheTextWhileTheSelectionRunsAhead() {
        let typed = "/"
        #expect(ChatMentions.caret(at: typed.endIndex, in: "") == 0)
        #expect(ChatMentions.caret(at: "um texto longo".endIndex, in: "olá") == 3)
        #expect(ChatMentions.caret(at: "olá".endIndex, in: "olá mundo") == 3)
    }

    @Test func ranksFileNamesThatStartWithTheQueryFirst() {
        #expect(Array(ChatMentions.rank(Self.files, query: "main").prefix(2)) == ["src/main.ts", "docs/main-notes.md"])
        #expect(ChatMentions.rank(Self.files, query: "cvpane") == ["src/components/ChatView/ChatPane.tsx"])
        #expect(ChatMentions.rank(Self.files, query: "", limit: 2) == Array(Self.files.prefix(2)))
    }

    @Test func insertingAMentionMovesTheCaretAfterIt() {
        let edit = ChatMentions.insert("src/main.ts", at: ChatMention(start: 4, query: "ma"), in: "fix @ma please",
                                       caret: 7)
        #expect(edit.text == "fix @src/main.ts  please")
        #expect(edit.caret == 17)
    }

    @Test func draftsAreKeyedByConversationOrByPane() {
        #expect(ChatDrafts.draftId("0:chat-abc") == "chat-abc")
        #expect(ChatDrafts.draftId("grid:chat-pane:chat-abc") == "chat-abc")
        #expect(ChatDrafts.draftId("1:draft") == "1:draft")
    }

    @Test func aDraftSurvivesASaveAndAnEmptyTextRemovesIt() {
        var drafts = ChatDrafts()
        #expect(drafts.save("half a thought", for: "0:chat-a", at: 1) == true)
        #expect(drafts.save("half a thought", for: "1:chat-a", at: 2) == false)
        let reloaded = ChatDrafts(data: drafts.encoded())
        #expect(reloaded.text(for: "1:chat-a") == "half a thought")
        #expect(drafts.save("", for: "0:chat-a", at: 3) == true)
        #expect(drafts.kept.isEmpty)
        #expect(ChatDrafts(data: Data("not json".utf8)).entries.isEmpty)
    }

    @Test func draftsAreCappedInSizeAndNumber() {
        var drafts = ChatDrafts()
        let total = ChatDrafts.maxDrafts + 5
        for index in 0..<total {
            let text = index == total - 1 ? String(repeating: "x", count: 30_000) : "t\(index)"
            drafts.save(text, for: "0:chat-\(index)", at: Double(1_000 + index))
        }
        let kept = drafts.kept
        #expect(kept.count == ChatDrafts.maxDrafts)
        #expect(kept["chat-0"] == nil)
        #expect(kept["chat-\(total - 1)"]?.text.count == ChatDrafts.maxCharacters)
    }

    @Test func forgettingADeletedChatDropsItsDraft() {
        var drafts = ChatDrafts()
        drafts.save("never sent", for: "0:chat-gone", at: 1)
        drafts.save("new chat", for: "0:draft", at: 2)
        #expect(drafts.forget(["chat-gone"]) == true)
        #expect(drafts.text(for: "0:chat-gone").isEmpty)
        #expect(drafts.text(for: "0:draft") == "new chat")
    }

    @Test func attachmentsMergeWithoutRepeatsUpToTheLimit() {
        let first = ChatAttachment(path: "/a.txt", name: "a.txt", size: 1, image: false)
        let more = (0..<12).map { ChatAttachment(path: "/f\($0).png", name: "f\($0).png", size: 1, image: true) }
        let merged = ChatAttachments.merge([first], [first] + more)
        #expect(merged.count == ChatAttachments.maxAttachments)
        #expect(merged.filter { $0.path == "/a.txt" }.count == 1)
    }

    @Test func aPastedImageIsSavedWithASafeName() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "alethe-paste-\(UUID().uuidString)")
        let saved = try ChatAttachments.save(Data([1, 2, 3]), named: "my shot?.png", in: ChatFiles(directory: folder),
                                             at: 1_700)
        #expect(saved.name == "1700-my_shot_.png")
        #expect(saved.image)
        #expect(saved.size == 3)
        let tooBig = Data(count: ChatAttachments.maxPasteBytes + 1)
        #expect(throws: ChatAttachmentError.self) {
            try ChatAttachments.save(tooBig, named: "big.png", in: ChatFiles(directory: folder), at: 1)
        }
    }

    @Test func imagesOverTheFiveMegabyteLimitGoAsPaths() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "alethe-limit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let image = folder.appending(path: "shot.png")
        try Data(count: 4 * 1_024 * 1_024).write(to: image)
        let attachment = ChatAttachment(path: image.path(percentEncoded: false), name: "shot.png", size: 0, image: true)
        let content = ChatTurnInput.claudeContent("see", attachments: [attachment],
                                                  limit: ChatSessionEnvironment.defaultImageLimit)
        #expect(content.count == 1)
        #expect(content.first?.objectValue?["text"]?.stringValue?.hasSuffix("shot.png") == true)
    }

    @Test func sizesReadLikeTheWindowsApp() {
        #expect(ChatAttachments.formatSize(512) == "512 B")
        #expect(ChatAttachments.formatSize(12_800) == "13 KB")
        #expect(ChatAttachments.formatSize(1_572_864) == "1.5 MB")
    }
}
