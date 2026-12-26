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

    @Test func findsEveryMatchIgnoringCaseInOrder() {
        let login = ["u1", "a1", "a1"]
        let log = ["u1", "a1", "a1", "u2"]
        #expect(ChatFind.matches(in: Self.thread, query: "login") == login)
        #expect(ChatFind.matches(in: Self.thread, query: "  log  ") == log)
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
        #expect(ChatFind.count(of: "aa", in: "aaaa") == 2)
    }

    @Test func marksRangesInRenderedText() {
        let text = AttributedString("Login and login")
        let ranges = ChatFind.ranges(of: "LOGIN", in: text)
        let found = ranges.map { String(text[$0].characters) }
        #expect(found == ["Login", "login"])
    }

    @Test func stepsWrapAroundBothWays() {
        let matches = ["u1", "a1", "u2"]
        var progress = ChatFindProgress()
        progress.search("x")
        #expect(progress.current(in: matches) == 0)
        progress.step(-1, in: matches)
        #expect(progress.current(in: matches) == 2)
        progress.step(1, in: matches)
        #expect(progress.current(in: matches) == 0)
        #expect(progress.current(in: []) == nil)
        progress.step(1, in: [])
        #expect(progress.index == 0)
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

    @Test func activeItemIsTheLastPromptAtOrAboveTheTop() {
        let items = ChatOutline.items(Self.thread)
        #expect(ChatOutline.active(items, messages: Self.thread, visible: ["a1"]) == "u1")
        #expect(ChatOutline.active(items, messages: Self.thread, visible: ["u2", "a1"]) == "u1")
        #expect(ChatOutline.active(items, messages: Self.thread, visible: ["u2"]) == "u2")
        #expect(ChatOutline.active(items, messages: Self.thread, visible: []) == "u1")
    }
}
