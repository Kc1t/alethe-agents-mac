@testable import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite("Chat engine messages")
struct ChatEngineTests {
    private static func conversation(_ agent: ChatAgent = .claude) -> ChatConversation {
        ChatConversation(id: "c1", agent: agent, title: "t", cwd: NSTemporaryDirectory(), model: "opus",
                         permissionMode: .acceptEdits, createdAt: 0)
    }

    @Test func claudeStartsWithoutChromeAndResumesAtAMessage() throws {
        var conversation = Self.conversation()
        conversation.sessionId = "ab-12"
        conversation.resumeAt = "cd-34"
        conversation.effort = "high"
        let arguments = try ChatLaunch.arguments(for: ChatLaunchOptions(conversation: conversation))
        #expect(!arguments.contains("--chrome"))
        #expect(arguments.contains("--replay-user-messages"))
        let joined = arguments.joined(separator: " ")
        #expect(joined.contains("--permission-mode acceptEdits --model opus"))
        #expect(joined.contains("--resume ab-12 --resume-session-at cd-34 --fork-session --effort high"))
    }

    @Test func chromeIsAddedOnlyWhenAllowed() throws {
        var options = ChatLaunchOptions(conversation: Self.conversation())
        options.browser = .chrome
        #expect(try ChatLaunch.arguments(for: options).contains("--chrome"))
    }

    @Test func codexRunsTheAppServer() throws {
        var conversation = Self.conversation(.codex)
        conversation.sessionId = "thread-1"
        let options = ChatLaunchOptions(conversation: conversation)
        #expect(options.resumeSessionId == nil)
        #expect(try ChatLaunch.arguments(for: options) == ["app-server", "--stdio"])
    }

    @Test func badNamesAreRefused() {
        var options = ChatLaunchOptions(conversation: Self.conversation())
        options.effort = "huge"
        #expect(Self.refusal(options) == ChatLaunchError("unknown effort level: huge"))
        options.effort = nil
        options.model = "opus; rm"
        #expect(Self.refusal(options) == ChatLaunchError("invalid model name"))
        options.model = nil
        options.resumeSessionId = "../x"
        #expect(Self.refusal(options) == ChatLaunchError("invalid session id"))
        options.resumeSessionId = nil
        options.directory = "/no/such/folder/for/alethe"
        #expect(Self.refusal(options) == ChatLaunchError("folder_not_found"))
    }

    @Test func denyingSendsTheTypedReasonOrTheDefault() {
        let approval = ChatApproval(requestId: .string("r1"), agent: .claude, tool: "Bash", detail: "ls")
        let typed = ClaudeChatReplies.reply(to: approval, with: ChatApprovalAnswer(decision: .deny, message: " no "))
        #expect(Self.body(typed)?["message"]?.stringValue == "no")
        let empty = ClaudeChatReplies.reply(to: approval, with: ChatApprovalAnswer(decision: .deny))
        #expect(Self.body(empty)?["message"]?.stringValue == ClaudeChatReplies.declined)
        #expect(Self.body(empty)?["behavior"]?.stringValue == "deny")
    }

    @Test func allowingKeepsTheInputAndCanChangeTheMode() {
        var approval = ChatApproval(requestId: .string("r2"), agent: .claude, tool: "Edit", detail: "a.swift",
                                    input: ["file_path": .string("a.swift")])
        approval.suggestions = [.object(["type": .string("addRules")])]
        let session = ClaudeChatReplies.reply(to: approval, with: ChatApprovalAnswer(decision: .allowSession))
        #expect(Self.body(session)?["updatedInput"]?.objectValue?["file_path"]?.stringValue == "a.swift")
        #expect(Self.body(session)?["updatedPermissions"] == .array(approval.suggestions ?? []))
        let mode = ClaudeChatReplies.reply(to: approval, with: ChatApprovalAnswer(decision: .allow, mode: .acceptEdits))
        let change = Self.body(mode)?["updatedPermissions"]?.arrayValue?.first?.objectValue
        #expect(change?["mode"]?.stringValue == "acceptEdits")
    }

    @Test func answersAreJoinedForAQuestion() {
        var approval = ChatApproval(requestId: .string("r3"), agent: .claude, tool: ChatApprovals.questionTool,
                                    detail: "Which?")
        approval.questions = []
        let answer = ChatApprovalAnswer(decision: .allow, answers: ["Which?": ["A", "B"]])
        let input = Self.body(ClaudeChatReplies.reply(to: approval, with: answer))?["updatedInput"]?.objectValue
        #expect(input?["answers"]?.objectValue?["Which?"]?.stringValue == "A, B")
    }

    @Test func codexThreadFollowsThePermissionMode() {
        var conversation = Self.conversation(.codex)
        conversation.permissionMode = .plan
        let open = CodexChatThread.open(conversation)
        #expect(open["method"]?.stringValue == "thread/start")
        let params = open["params"]?.objectValue
        #expect(params?["sandbox"]?.stringValue == "read-only")
        #expect(params?["approvalPolicy"]?.stringValue == "never")
        conversation.sessionId = "thread-9"
        #expect(CodexChatThread.open(conversation)["method"]?.stringValue == "thread/resume")
    }

    @Test func filesAreListedAndLargeImagesGoAsPaths() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "alethe-input-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let small = folder.appending(path: "small.png")
        let large = folder.appending(path: "large.jpg")
        try Data(repeating: 1, count: 30).write(to: small)
        try Data(repeating: 2, count: 3_000).write(to: large)
        let attachments = [
            ChatAttachment(path: "/tmp/notes.txt", name: "notes.txt", size: 10, image: false),
            ChatAttachment(path: small.path(percentEncoded: false), name: "small.png", size: 30, image: true),
            ChatAttachment(path: large.path(percentEncoded: false), name: "large.jpg", size: 3_000, image: true),
        ]
        let content = ChatTurnInput.claudeContent("look", attachments: attachments, limit: 1_000)
        #expect(content.count == 2)
        let text = content.first?.objectValue?["text"]?.stringValue ?? ""
        #expect(text.hasPrefix("look\n\nAttached files (read them from disk):\n- /tmp/notes.txt\n- "))
        #expect(text.hasSuffix("large.jpg"))
        let source = content.last?.objectValue?["source"]?.objectValue
        #expect(source?["media_type"]?.stringValue == "image/png")
    }

    @Test func linesKeepWholeNumbersAndPlainSlashes() {
        let message: JSONObject = ["id": .number(2), "method": .string("thread/start")]
        let line = String(validating: ChatJSONLine.render(message), as: UTF8.self) ?? ""
        #expect(line.contains(#""id":2"#))
        #expect(line.contains("thread/start"))
        #expect(line.hasSuffix("\n"))
        #expect(ChatJSONLine.event(from: "not json")?["type"]?.stringValue == "raw")
        #expect(ChatJSONLine.errorEvent(from: "   ") == nil)
    }

    @Test func onlyStreamedTextIsBatched() {
        let stream: JSONObject = ["type": .string("stream_event")]
        let assistant: JSONObject = ["type": .string("assistant")]
        let delta: JSONObject = ["method": .string("item/agentMessage/delta")]
        let request: JSONObject = ["id": .number(3), "method": .string("item/x/delta")]
        let claude = ChatAgent.claude
        let codex = ChatAgent.codex
        #expect(ChatStreamDelta.isDelta(stream, agent: claude))
        #expect(!ChatStreamDelta.isDelta(assistant, agent: claude))
        #expect(ChatStreamDelta.isDelta(delta, agent: codex))
        #expect(!ChatStreamDelta.isDelta(request, agent: codex))
    }

    private static func refusal(_ options: ChatLaunchOptions) -> ChatLaunchError? {
        do {
            _ = try ChatLaunch.arguments(for: options)
            return nil
        } catch {
            return error
        }
    }

    @Test func aCodexToolResultThatSaysItFailedIsAnError() {
        let content: JSONValue = .array([.object(["type": .string("text"), "text": .string("refused")])])
        let failed: JSONObject = ["type": .string("mcpToolCall"), "status": .string("completed"),
                                  "result": .object(["content": content, "isError": .bool(true)])]
        let fine: JSONObject = ["type": .string("mcpToolCall"), "status": .string("completed"),
                                "result": .object(["content": content])]
        #expect(CodexChatTools.outcome(failed).isError)
        #expect(CodexChatTools.outcome(failed).result == "refused")
        #expect(!CodexChatTools.outcome(fine).isError)
    }

    private static func body(_ reply: JSONObject) -> JSONObject? {
        reply["response"]?.objectValue?["response"]?.objectValue
    }
}
