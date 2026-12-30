import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite("Going back in a chat")
struct ChatRewindTests {
    private static let claude = """
    count=0
    while IFS= read -r line; do
      printf '%s\\n' "$line" >> "$log"
      case "$line" in
        *'"type":"user"'*)
          count=$((count + 1))
          echo '{"type":"system","subtype":"init","session_id":"0f0f-1"}'
          echo '{"type":"assistant","uuid":"a-'"$count"'","message":{"content":[{"type":"text","text":"ok"}]}}'
          echo '{"type":"result","subtype":"success","session_id":"0f0f-1"}'
          ;;
        *reload_plugins*)
          id=$(printf '%s' "$line" | sed -n 's/.*"request_id":"\\([^"]*\\)".*/\\1/p')
          answer='"subtype":"success","response":{"plugins":[1,2],"error_count":1}'
          echo '{"type":"control_response","response":{"request_id":"'"$id"'",'"$answer"'}}'
          ;;
        *set_model*)
          id=$(printf '%s' "$line" | sed -n 's/.*"request_id":"\\([^"]*\\)".*/\\1/p')
          echo '{"type":"control_response","response":{"request_id":"'"$id"'","subtype":"success"}}'
          ;;
      esac
    done
    """

    private static func codex(revert: String) -> String {
        """
        while IFS= read -r line; do
          printf '%s\\n' "$line" >> "$log"
          id=$(printf '%s' "$line" | sed -n 's/.*"id":\\([0-9]*\\).*/\\1/p')
          case "$line" in
            *'"method":"thread/start"'*) echo '{"id":2,"result":{"thread":{"id":"thread-1"}}}' ;;
            *'"method":"turn/start"'*)
              echo '{"method":"turn/started","params":{"turn":{"id":"turn-1"}}}'
              echo '{"method":"turn/completed","params":{"turn":{"id":"turn-1","status":"completed"}}}'
              ;;
            *'"method":"thread/revert"'*) echo '{"id":'"$id"',\(revert)}' ;;
            *'"method":"thread/compact/start"'*) echo '{"id":'"$id"',"result":{}}' ;;
          esac
        done
        """
    }

    private static func say(_ text: String, in session: ChatSession) async -> ChatSessionSnapshot {
        await session.submit(text)
        return await FakeChatCLI.eventually(session) { !$0.live.busy }
    }

    private static func prompts(_ snapshot: ChatSessionSnapshot) -> [ChatUserMessage] {
        snapshot.conversation.messages.compactMap { message in
            guard case .user(let prompt) = message else { return nil }
            return prompt
        }
    }

    @Test func claudeGoesBackToTheReplyBeforeTheMessage() async throws {
        let cli = try FakeChatCLI(Self.claude)
        let session = cli.session()
        _ = await Self.say("first", in: session)
        try await Task.sleep(for: .milliseconds(5))
        let done = await Self.say("second", in: session)
        let second = try #require(Self.prompts(done).last)
        #expect(ChatRewind.allows(done.conversation, at: second.id, busy: false))
        #expect(!ChatRewind.allows(done.conversation, at: second.id, busy: true))
        #expect(try await session.rewind(to: second.id) == "second")
        let back = await session.snapshot
        #expect(Self.prompts(back).map(\.text) == ["first"])
        #expect(back.conversation.resumeAt == "a-1")
        #expect(back.conversation.sessionId == "0f0f-1")
        #expect(!back.isRunning)
        _ = await Self.say("another", in: session)
        #expect(cli.arguments.contains("--resume-session-at a-1"))
        await session.stop()
    }

    @Test func claudeStartsOverWhenTheFirstMessageIsRemoved() async throws {
        let cli = try FakeChatCLI(Self.claude)
        let session = cli.session()
        let done = await Self.say("first", in: session)
        let first = try #require(Self.prompts(done).first)
        #expect(try await session.rewind(to: first.id) == "first")
        let back = await session.snapshot
        #expect(back.conversation.messages.isEmpty)
        #expect(back.conversation.sessionId == nil && back.conversation.resumeAt == nil)
        await session.stop()
    }

    @Test func codexKeepsTheMessagesUntilItConfirms() async throws {
        let cli = try FakeChatCLI(Self.codex(revert: #""error":{"message":"no such turn"}"#))
        let session = cli.session(.codex)
        let done = await Self.say("first", in: session)
        let first = try #require(Self.prompts(done).first)
        #expect(ChatRewind.allows(done.conversation, at: first.id, busy: false))
        await #expect(throws: ChatSessionError("no such turn")) { try await session.rewind(to: first.id) }
        #expect(await session.snapshot.conversation.messages.count == done.conversation.messages.count)
        await session.stop()
    }

    @Test func codexGoesBackAndCompacts() async throws {
        let cli = try FakeChatCLI(Self.codex(revert: #""result":{}"#))
        let session = cli.session(.codex)
        let done = await Self.say("first", in: session)
        try await session.compact()
        #expect(cli.received.contains("thread/compact/start") || cli.received.contains("thread\\/compact\\/start"))
        let first = try #require(Self.prompts(done).first)
        #expect(try await session.rewind(to: first.id) == "first")
        #expect(await session.snapshot.conversation.messages.isEmpty)
        #expect(cli.received.contains(#""beforeTurnId":"turn-1""#))
        await session.stop()
    }

    @Test func pluginsReloadInTheRunningChatOnly() async throws {
        let cli = try FakeChatCLI(Self.claude)
        let session = cli.session()
        #expect(await session.reloadPlugins() == .notRunning)
        _ = await Self.say("first", in: session)
        #expect(await session.reloadPlugins() == .reloaded(plugins: 2, errors: 1))
        await session.stop()
    }

    @Test func aNewModelGoesToTheRunningChatAndClearsTheEffort() async throws {
        let cli = try FakeChatCLI(Self.claude)
        let session = cli.session()
        _ = await Self.say("first", in: session)
        let pid = cli.pid
        await session.setModel("sonnet")
        _ = await Self.say("second", in: session)
        #expect(cli.received.contains(#""subtype":"set_model""#))
        #expect(cli.pid == pid)
        await session.setEffort("high")
        await session.setModel("opus")
        let snapshot = await session.snapshot
        #expect(snapshot.conversation.effort == nil && snapshot.conversation.model == "opus")
        await session.stop()
    }

    @Test func permissionModesGoRound() {
        #expect(ChatOptions.mode(after: .standard) == .acceptEdits)
        #expect(ChatOptions.mode(after: .plan) == .bypassPermissions)
        #expect(ChatOptions.mode(after: .bypassPermissions) == .standard)
    }

    @Test func failuresAreReadable() {
        #expect(ChatFailure("exit code 137") == .exitCode("137"))
        #expect(ChatFailure("claude_not_found") == .notInstalled)
        #expect(ChatFailure("folder_not_found") == .folderMissing)
        #expect(ChatFailure("process stopped") == .notRunning)
        #expect(ChatFailure("mcp config not found: x") == .mcpConfig)
        #expect(ChatFailure("weird") == .other("weird"))
        #expect(ChatFailure.needsSignIn("Not logged in · Please run /login"))
        #expect(ChatFailure.needsSignIn("API Error: 401"))
        #expect(!ChatFailure.needsSignIn("exit code 1"))
        #expect(ChatFailure.hitLimit("Claude usage limit reached"))
    }

    @Test func skillsNamedInAPromptAreFound() {
        let skills = ["brand", "review"].map { ChatSkill(name: $0, description: "", path: "/s/\($0)/SKILL.md") }
        #expect(ChatSkills.mentioned(in: "use $brand here", skills).map(\.name) == ["brand"])
        #expect(ChatSkills.mentioned(in: "no skill", skills).isEmpty)
    }

    @Test func questionsHaveOnePageEachAndAReview() {
        let questions = ["a", "b"].map { id in
            ChatQuestion(id: id, header: id, question: id, options: [], multiSelect: false, allowOther: true)
        }
        var answers = ChatQuestionAnswers(questions: questions)
        #expect(answers.lastPage == 2 && answers.question(on: 2) == nil && answers.page(9) == 2)
        answers.type("  ", in: questions[0])
        #expect(!answers.isAnswered(questions[0]))
        answers.type("x", in: questions[0])
        #expect(answers.isAnswered(questions[0]) && !answers.isComplete)
        #expect(ChatQuestionAnswers(questions: [questions[0]]).lastPage == 0)
    }

    @Test func terminalCommandsKeepTheirArguments() {
        #expect(ChatSlash.terminalInput("diff", " main ") == "/diff main")
        #expect(ChatSlash.terminalInput("doctor", "") == "/doctor")
    }
}
