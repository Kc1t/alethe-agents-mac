import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite("Chat images and links")
struct ChatMediaTests {
    @Test func splitsTextAroundLinks() {
        let expected = [
            ChatLinkedPart(text: "open "),
            ChatLinkedPart(text: "https://a.dev/x", link: URL(string: "https://a.dev/x")),
            ChatLinkedPart(text: ", then go"),
        ]
        #expect(ChatMedia.splitLinks("open https://a.dev/x, then go") == expected)
    }

    @Test func linksStopAtBracketsAndQuotes() {
        let parts = ChatMedia.splitLinks("(see HTTPS://a.dev/y) and \"http://b.dev\"")
        let linked = parts.filter { $0.link != nil }.map(\.text)
        #expect(linked == ["HTTPS://a.dev/y", "http://b.dev"])
        #expect(parts.map(\.text).joined() == "(see HTTPS://a.dev/y) and \"http://b.dev\"")
    }

    @Test func aBareSchemeIsNotALink() {
        let bare = [ChatLinkedPart(text: "try https://.")]
        let plain = [ChatLinkedPart(text: "plain text")]
        #expect(ChatMedia.splitLinks("try https://.") == bare)
        #expect(ChatMedia.splitLinks("plain text") == plain)
    }

    @Test func detectsImageURLsAndPaths() throws {
        #expect(ChatMedia.isImageURL(try #require(URL(string: "https://a.dev/shot.PNG?w=2"))))
        #expect(!ChatMedia.isImageURL(try #require(URL(string: "https://a.dev/page"))))
        #expect(!ChatMedia.isImageURL(URL(filePath: "/tmp/shot.png")))
        #expect(ChatMedia.isImagePath("C:\\shots\\ui.webp"))
        #expect(ChatMedia.isImagePath(" shots/ui.jpeg "))
        #expect(!ChatMedia.isImagePath("src/app.tsx"))
        #expect(!ChatMedia.isImagePath(".png"))
    }

    @Test func resolvesLocalImagesAgainstTheFolder() throws {
        let relative = try #require(URL(string: "shots/a%20b.png"))
        #expect(ChatMedia.localPath(relative, cwd: "/work/app") == "/work/app/shots/a b.png")
        #expect(ChatMedia.localPath(URL(filePath: "/tmp/x.png"), cwd: "/work/app") == "/tmp/x.png")
        #expect(ChatMedia.localPath(relative, cwd: "") == "shots/a b.png")
    }

    @Test func resolvesToolPathsAndNamesThemFromTheFolder() {
        #expect(ChatMedia.localPath("shots/a.png", cwd: "/work/app/") == "/work/app/shots/a.png")
        #expect(ChatMedia.localPath("/abs/a.png", cwd: "/work/app") == "/abs/a.png")
        #expect(ChatMedia.relativePath("/work/app/shots/a.png", cwd: "/work/app/") == "shots/a.png")
        #expect(ChatMedia.relativePath("/Work/App/a.png", cwd: "/work/app") == "a.png")
        #expect(ChatMedia.relativePath("/other/a.png", cwd: "/work/app") == "/other/a.png")
        #expect(ChatMedia.relativePath("/work/apple/a.png", cwd: "/work/app") == "/work/apple/a.png")
    }

    @Test func showsTheImageOfAFinishedReadOrWrite() {
        var read = ChatToolBlock(id: "t1", name: "Read", input: ["file_path": .string("/w/ui.png")], startedAt: 0)
        #expect(ChatMedia.toolImage(read) == nil)
        read.endedAt = 1
        #expect(ChatMedia.toolImage(read) == "/w/ui.png")
        read.isError = true
        #expect(ChatMedia.toolImage(read) == nil)
        var edit = ChatToolBlock(id: "t2", name: "Edit", input: ["file_path": .string("/w/ui.png")], startedAt: 0)
        edit.endedAt = 1
        #expect(ChatMedia.toolImage(edit) == nil)
        var code = ChatToolBlock(id: "t3", name: "Write", input: ["file_path": .string("/w/app.ts")], startedAt: 0)
        code.endedAt = 1
        #expect(ChatMedia.toolImage(code) == nil)
    }
}
