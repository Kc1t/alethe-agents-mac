import AletheChat
import AletheFoundation
import Testing

@Suite("Chat thread scrolling")
struct ChatThreadTests {
    private struct ScrolledThread {
        static let viewport: Double = 400
        var height: Double = 2_000
        var top: Double = 1_600
        var follow = ChatScrollFollow()

        var bottom: Double { height - Self.viewport }

        mutating func scroll(to value: Double) {
            top = max(0, min(value, bottom))
            follow.scrolled(top: top, distanceFromBottom: height - top - Self.viewport)
        }

        mutating func grow(_ amount: Double) {
            height += amount
            guard follow.followsGrowth else { return }
            top = bottom
            follow.pinned(top: top)
        }
    }

    @Test func followsTheReplyWhileItGrows() {
        var view = ScrolledThread()
        view.grow(300)
        #expect(view.top == view.bottom)
    }

    @Test func stopsFollowingOnceThePersonScrollsUpAndOffersTheWayBack() {
        var view = ScrolledThread()
        view.scroll(to: view.bottom)
        view.scroll(to: view.bottom - ChatScrollFollow.awayDistance - 100)
        let readingAt = view.top
        view.grow(300)
        #expect(view.top == readingAt)
        #expect(view.follow.away)
    }

    @Test func letsGoOnTheFirstWheelTurnUpwards() {
        var view = ScrolledThread()
        view.follow.wheel(deltaY: -40)
        let before = view.top
        view.grow(300)
        #expect(view.top == before)
    }

    @Test func followsAgainNearTheEnd() {
        var view = ScrolledThread()
        view.scroll(to: view.bottom - 500)
        view.scroll(to: view.bottom - ChatScrollFollow.stickDistance + 10)
        view.grow(300)
        #expect(view.top == view.bottom)
    }

    @Test func doesNotMoveTheTextWhileThePersonSelectsIt() {
        var view = ScrolledThread()
        view.follow.hold()
        let before = view.top
        view.grow(300)
        #expect(view.top == before)
        view.follow.release()
        view.grow(10)
        #expect(view.top == view.bottom)
    }

    @Test func jumpingToTheEndFollowsAgain() {
        var view = ScrolledThread()
        view.scroll(to: 0)
        #expect(view.follow.away)
        view.follow.jump()
        view.grow(300)
        #expect(!view.follow.away)
        #expect(view.top == view.bottom)
    }

    @Test func toolStepsShowTheirFirstInputLine() {
        let tool = ChatToolBlock(id: "t1", name: "Bash", input: ["command": .string("npm test\n--watch")], startedAt: 0)
        #expect(ChatToolSummary.detail(tool) == "npm test")
        #expect(ChatToolSummary.lineCount("a\nb\nc") == 3)
        #expect(!ChatToolSummary.failed(tool))
    }
}
