import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite("Chat find and outline")
struct ChatFindTests {
    private static func user(_ id: String, _ text: String) -> ChatMessage {
        .user(ChatUserMessage(id: id, text: text, at: 0))
    }

    private static func reply(_ id: String, _ blocks: [ChatBlock]) -> ChatMessage {
        .assistant(ChatAssistantMessage(id: id, blocks: blocks, startedAt: 0))
    }

    private static let thread: [ChatMessage] = [
        user("u1", "Fix the Login page"),
        reply("a1", [.text(ChatTextBlock(text: "The login form posts twice. LOGIN works now.")),
                     .thinking(ChatThinkingBlock(text: "login login login")),
                     .plan(ChatPlanBlock(steps: [ChatPlanStep(text: "login", status: .pending)])),
                     .tool(ChatToolBlock(id: "t1", name: "Bash", input: ["command": .string("login")], startedAt: 0))]),
        user("u2", "And the logout?"),
    ]

    private static func owners(_ matches: [ChatFindMatch]) -> [String] { matches.map(\.messageId) }

    @Test func findsEveryMatchIgnoringCaseInOrder() {
        let login = ["u1", "a1", "a1"]
        let log = ["u1", "a1", "a1", "u2"]
        #expect(Self.owners(ChatFind.matches(in: Self.thread, query: "login")) == login)
        #expect(Self.owners(ChatFind.matches(in: Self.thread, query: "  log  ")) == log)
    }

    @Test func eachMatchKnowsItsPieceAndPlace() {
        let found = ChatFind.matches(in: Self.thread, query: "login")
        let reply = "The login form posts twice. LOGIN works now."
        let expected = [ChatFindMatch(messageId: "u1", piece: "Fix the Login page", occurrence: 0),
                        ChatFindMatch(messageId: "a1", piece: reply, occurrence: 0),
                        ChatFindMatch(messageId: "a1", piece: reply, occurrence: 1)]
        #expect(found == expected)
    }

    @Test func countsOnlyTheTextThatIsShown() {
        let markdown = "**login** [login](https://login.dev) and `login.dev`"
        let messages = [Self.reply("a1", [.text(ChatTextBlock(text: markdown))])]
        #expect(ChatFind.matches(in: messages, query: "login").count == 3)
        let hidden = [Self.reply("a3", [.text(ChatTextBlock(text: "**login** [x](https://login.dev)"))])]
        #expect(ChatFind.matches(in: hidden, query: "login").count == 1)
        let fenced = "```login\nlet x = 1\n```"
        #expect(ChatFind.matches(in: [Self.reply("a2", [.text(ChatTextBlock(text: fenced))])], query: "login").isEmpty)
    }

    @Test func searchesHeadingsListsQuotesTablesAndHtml() {
        let markdown = """
        # Login

        - a login item
        > quoted login

        | login | b |
        | --- | --- |
        | c | login |

        <div>login</div>
        """
        let messages = [Self.reply("a1", [.text(ChatTextBlock(text: markdown))])]
        #expect(ChatFind.matches(in: messages, query: "login").count == 6)
    }

    @Test func blankQueryFindsNothing() {
        #expect(ChatFind.matches(in: Self.thread, query: "   ").isEmpty)
        #expect(ChatFind.matches(in: Self.thread, query: "missing").isEmpty)
    }

    @Test func stopsAtTheMatchLimit() {
        let long = Self.user("u1", String(repeating: "ab ", count: ChatFind.maxMatches + 50))
        #expect(ChatFind.matches(in: [long, Self.user("u2", "ab")], query: "ab").count == ChatFind.maxMatches)
    }

    @Test func overlappingTextCountsOncePerPlace() {
        #expect(ChatFind.ranges(of: "aa", in: AttributedString("aaaa")).count == 2)
    }

    @Test func marksRangesInRenderedText() {
        let text = AttributedString("Login and login")
        let ranges = ChatFind.ranges(of: "LOGIN", in: text)
        let found = ranges.map { String(text[$0].characters) }
        #expect(found == ["Login", "login"])
    }

    @Test func stepsWrapAroundBothWays() {
        var progress = ChatFindProgress()
        progress.search("x")
        #expect(progress.current(count: 3) == 0)
        progress.step(-1, count: 3)
        #expect(progress.current(count: 3) == 2)
        progress.step(1, count: 3)
        #expect(progress.current(count: 3) == 0)
        progress.step(-7, count: 3)
        #expect(progress.current(count: 3) == 2)
        #expect(progress.current(count: 0) == nil)
        progress.step(1, count: 0)
        #expect(progress.index == 2)
    }

    @Test func currentStaysInRangeWhenMatchesShrink() {
        var progress = ChatFindProgress()
        progress.search("x")
        progress.step(4, count: 5)
        #expect(progress.current(count: 5) == 4)
        #expect(progress.current(count: 2) == 1)
        progress.step(1, count: 2)
        #expect(progress.current(count: 2) == 0)
    }

    @Test func outlineListsPromptsButNotShellRuns() {
        var shell = ChatUserMessage(id: "s1", text: "ls", at: 0)
        shell.shell = ChatShellRun(status: .running)
        let messages = Self.thread + [.user(shell), Self.user("u3", "  \n ")]
        let ids = ChatOutline.items(messages).map(\.id)
        #expect(ids == ["u1", "u2"])
        #expect(ChatOutline.shows(ChatOutline.items(messages)))
        #expect(!ChatOutline.shows(ChatOutline.items(Array(Self.thread.prefix(2)))))
    }

    @Test func outlineLabelIsTheFirstLineCut() {
        let long = String(repeating: "x", count: 70)
        #expect(ChatOutline.firstLine("  first\nsecond", limit: 56) == "first")
        #expect(ChatOutline.firstLine(long, limit: 56) == String(repeating: "x", count: 55) + "…")
    }

    @Test func outlineLabelNeverTrapsOnATinyLimit() {
        #expect(ChatOutline.firstLine("hello", limit: 0) == "…")
    }

    @Test func activeItemIsTheLastPromptAboveThePointThreeLine() {
        let items = ChatOutline.items(Self.thread)
        #expect(ChatOutline.active(items, tops: ["u1": -400, "u2": 250], height: 1_000) == "u2")
        #expect(ChatOutline.active(items, tops: ["u1": -400, "u2": 301], height: 1_000) == "u1")
        #expect(ChatOutline.active(items, tops: ["u2": 900], height: 1_000) == "u1")
        #expect(ChatOutline.active(items, tops: [:], height: 1_000) == "u1")
        #expect(ChatOutline.active([], tops: [:], height: 1_000) == nil)
    }
}
