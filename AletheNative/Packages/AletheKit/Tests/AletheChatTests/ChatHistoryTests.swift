import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite struct ChatHistoryTests {
    private typealias Support = ClaudeStreamSupport

    @Test func followsTaskCreateAndTaskUpdate() {
        let state = Support.run([
            Support.toolUse("c1", "TaskCreate", #"{"subject":"Read the code"}"#),
            Support.toolResult("c1", "Task #1 created successfully: Read the code"),
            Support.toolUse("c2", "TaskCreate", #"{"subject":"Fix it"}"#),
            Support.toolResult("c2", "Task #2 created successfully: Fix it"),
            Support.toolUse("u1", "TaskUpdate", #"{"taskId":"1","status":"completed"}"#),
            Support.toolResult("u1", "Updated"),
            Support.toolUse("u2", "TaskUpdate", #"{"taskId":"2","status":"in_progress"}"#),
            Support.toolResult("u2", "Updated"),
        ])
        #expect(ChatTodos.current(state.conversation) == [
            ChatTodo(id: "1", text: "Read the code", status: .completed),
            ChatTodo(id: "2", text: "Fix it", status: .inProgress),
        ])
    }

    @Test func takesTheWholeListFromTodoWrite() {
        let todos = #"{"todos":[{"content":"Plan","activeForm":"Planning","status":"in_progress"},"#
            + #"{"content":"Ship","activeForm":"Shipping","status":"pending"}]}"#
        let state = Support.run([Support.toolUse("w1", "TodoWrite", todos)])
        #expect(ChatTodos.current(state.conversation) == [
            ChatTodo(text: "Planning", status: .inProgress), ChatTodo(text: "Ship", status: .pending),
        ])
    }

    @Test func namesModelsTheWayPeopleSayThem() {
        #expect(ChatFormat.modelLabel("claude-opus-5-5") == "Opus 5.5")
        #expect(ChatFormat.modelLabel("claude-sonnet-4-20250514") == "Sonnet 4")
        #expect(ChatFormat.modelLabel("claude-opus-4-1-20250805") == "Opus 4.1")
        #expect(ChatFormat.modelLabel("opus") == "Opus")
    }

    @Test func titlesAConversationByTheFirstLineOfItsPrompt() {
        #expect(ChatFormat.titleFromPrompt("  fix the parser\nit drops events") == "fix the parser")
        #expect(ChatFormat.titleFromPrompt(String(repeating: "x", count: 80)).count == 60)
    }

    @Test func rebuildsATerminalSessionAsChatTurns() {
        var base = Support.conversation()
        base.messages = []
        let entries = [
            #"{"type":"user","timestamp":"2026-12-08T10:00:00Z","message":{"role":"user","content":"fix the parser"}}"#,
            #"{"type":"user","isMeta":true,"message":{"role":"user","content":"Caveat: ignore"}}"#,
            #"{"type":"assistant","timestamp":"2026-12-08T10:00:02Z","message":{"model":"claude-opus-5-5","#
                + #""content":[{"type":"tool_use","id":"t1","name":"Read","input":{}}]}}"#,
            #"{"type":"user","timestamp":"2026-12-08T10:00:03Z","#
                + #""message":{"content":[{"type":"tool_result","tool_use_id":"t1","content":"ok"}]}}"#,
            #"{"type":"assistant","timestamp":"2026-12-08T10:00:05Z","message":{"model":"claude-opus-5-5","#
                + #""content":[{"type":"text","text":"Fixed."}]}}"#,
            #"{"type":"user","timestamp":"2026-12-08T10:01:00Z","#
                + #""message":{"role":"user","content":"<command-name>/clear</command-name>"}}"#,
        ].map(Support.object)
        let result = ChatTurns.fromClaudeTranscript(base, entries: entries)
        #expect(result.resolvedModel == "claude-opus-5-5")
        #expect(result.messages.map(\.role) == ["user", "assistant"])
        let reply = Support.lastReply(result)
        #expect(reply?.blocks.map(\.kind) == ["tool", "text"])
        #expect(reply?.endedAt != nil)
        #expect(result.updatedAt == 1_796_724_060_000)
    }

    @Test func carriesPromptsRepliesAndToolCallsToTheNextAgent() {
        var conversation = Support.conversation()
        var tool = ChatToolBlock(id: "t1", name: "Bash", input: ["command": .string("npm test")], startedAt: 0)
        tool.isError = true
        var reply = ChatAssistantMessage(id: "a1", blocks: [.tool(tool), .text(ChatTextBlock(text: "The test fails."))],
                                         startedAt: 0)
        reply.endedAt = 1
        conversation.messages.append(.assistant(reply))
        let context = ChatFormat.handoffContext(conversation, agent: "Claude Code")
        #expect(context.contains("started with Claude Code") && context.contains("User: fix the parser"))
        #expect(context.contains("[tools: Bash npm test (failed)]") && context.contains("The test fails."))
        #expect(!context.contains("left out"))
    }

    @Test func keepsTheMostRecentMessagesWhenTheConversationIsLong() {
        var conversation = Support.conversation()
        conversation.messages = (0..<40).map { index in
            .user(ChatUserMessage(id: "u\(index)", text: "message \(index) " + String(repeating: "x", count: 600),
                                  at: Double(index)))
        }
        let context = ChatFormat.handoffContext(conversation, agent: "Codex")
        #expect(context.contains("message 39") && !context.contains("message 0 ") && context.contains("left out"))
    }

    @Test func writesPromptsRepliesAndToolLinesInOrder() {
        var conversation = Support.conversation()
        var tool = ChatToolBlock(id: "t1", name: "Bash", input: ["command": .string("npm test")], startedAt: 0)
        tool.endedAt = 1
        var reply = ChatAssistantMessage(id: "a1", blocks: [.tool(tool), .text(ChatTextBlock(text: "Fixed."))],
                                         startedAt: 0)
        reply.endedAt = 1
        conversation.messages.append(.assistant(reply))
        let expected = ["# fix the parser", "", "`D:\\repo`", "", "## You", "", "fix the parser", "",
                        "## Claude Code", "", "> Bash npm test", "", "Fixed.", ""].joined(separator: "\n")
        #expect(ChatFormat.conversationMarkdown(conversation, user: "You", agent: "Claude Code") == expected)
    }

    @Test func aLongTranscriptReturnsOnlyTheNewestEntries() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "alethe-history-\(UUID().uuidString).jsonl")
        defer { try? FileManager.default.removeItem(at: url) }
        let total = ChatTranscript.lineLimit + 25
        let lines = (0..<total).map { #"{"type":"user","index":\#($0)}"# } + [#"{"type":"user","isSidechain":true}"#]
        try Data(lines.joined(separator: "\n").utf8).write(to: url)
        let history = ChatTranscript.read(atPath: url.path)
        #expect(history.count == ChatTranscript.lineLimit)
        #expect(history.first?["index"] == .number(25))
        #expect(history.last?["index"] == .number(Double(total - 1)))
    }

    @Test func imageDataAndToolResultsAreNotReturned() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "alethe-history-\(UUID().uuidString).jsonl")
        defer { try? FileManager.default.removeItem(at: url) }
        let entry = #"{"type":"user","toolUseResult":{"file":{"base64":"AAAA"}},"message":{"content":["#
            + #"{"type":"image","source":{"type":"base64","data":"AAAA"}},{"type":"tool_result","content":["#
            + #"{"type":"image","source":{"data":"AAAA"}},{"type":"text","text":"kept"}]}]}}"#
        try Data(entry.utf8).write(to: url)
        let slim = try #require(ChatTranscript.read(atPath: url.path).first)
        #expect(slim["toolUseResult"] == nil)
        let content = slim["message"]?.objectValue?["content"]?.arrayValue ?? []
        #expect(content.first == .object(["type": .string("image")]))
        let nested = content.last?.objectValue?["content"]?.arrayValue ?? []
        #expect(nested.first == .object(["type": .string("image")]))
        #expect(nested.last?.objectValue?["text"] == .string("kept"))
    }
}
