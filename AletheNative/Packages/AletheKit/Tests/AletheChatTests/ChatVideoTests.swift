import AletheChat
import Foundation
import Testing

@Suite struct ChatVideoTests {
    private func embed(_ link: String) -> String? {
        URL(string: link).flatMap(ChatVideo.init)?.embed.absoluteString
    }

    @Test func readsEveryYouTubeForm() {
        let expected = "https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ?autoplay=1"
        #expect(embed("https://youtu.be/dQw4w9WgXcQ") == expected)
        #expect(embed("https://www.youtube.com/watch?v=dQw4w9WgXcQ&feature=x") == expected)
        #expect(embed("https://m.youtube.com/shorts/dQw4w9WgXcQ") == expected)
        #expect(embed("https://youtu.be/dQw4w9WgXcQ?t=1h2m3s") == expected + "&start=3723")
        #expect(embed("https://youtu.be/dQw4w9WgXcQ?t=90") == expected + "&start=90")
    }

    @Test func readsVimeoAndLoom() {
        #expect(embed("https://vimeo.com/76979871") == "https://player.vimeo.com/video/76979871?autoplay=1")
        #expect(embed("https://www.loom.com/share/0281766fa2d04bb788eaf19e65135184")
            == "https://www.loom.com/embed/0281766fa2d04bb788eaf19e65135184?autoplay=1")
    }

    @Test func ignoresOtherLinks() {
        #expect(embed("https://example.com/watch?v=dQw4w9WgXcQ") == nil)
        #expect(embed("https://www.youtube.com/@channel") == nil)
        #expect(embed("https://vimeo.com/about") == nil)
    }

    @Test func keepsThreeDifferentVideosPerText() {
        let ids = ["aaaaaa1", "aaaaaa1", "aaaaaa2", "aaaaaa3", "aaaaaa4"]
        let text = ids.map { "see https://youtu.be/\($0)." }.joined(separator: " ")
        #expect(ChatVideo.videos(in: text).compactMap { $0.url.path().split(separator: "/").first.map(String.init) }
            == ["aaaaaa1", "aaaaaa2", "aaaaaa3"])
    }
}
