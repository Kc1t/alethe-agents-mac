import AletheChat
import AletheFoundation
import Darwin
import Foundation
import Testing

@Suite("Chat session with a scripted CLI")
struct ChatSessionTests {
    private static let claudeTurn = """
    while IFS= read -r line; do
      printf '%s\\n' "$line" >> "$log"
      case "$line" in
        *'"type":"user"'*)
          echo '{"type":"system","subtype":"init","session_id":"0f0f-1","model":"claude-opus"}'
          echo '{"type":"assistant","message":{"content":[{"type":"text","text":"hello"}]}}'
          echo '{"type":"result","subtype":"success","session_id":"0f0f-1","duration_ms":5}'
          ;;
      esac
    done
    """

    @Test func aTurnStartsTheCLIAndEndsWithTheReply() async throws {
        let cli = try FakeChatCLI(Self.claudeTurn)
        let session = cli.session()
        #expect(await session.send("  say hello  "))
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy }
        #expect(FakeChatCLI.replyText(done) == "hello")
        #expect(done.conversation.sessionId == "0f0f-1")
        #expect(done.isRunning)
        #expect(cli.received.contains(#""text":"say hello""#))
        #expect(cli.arguments.contains("--permission-mode default"))
        #expect(!cli.arguments.contains("--chrome"))
        await session.stop()
    }

    @Test func aCrashKeepsWhatTheCLIWroteToStandardError() async throws {
        let cli = try FakeChatCLI("read -r line\necho 'model not available' >&2\nexit 3\n")
        let session = cli.session()
        await session.send("hi")
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy && !$0.isRunning }
        #expect(FakeChatCLI.lastReply(done)?.error == "model not available")
        #expect(done.live.stderr == "model not available")
    }

    @Test func aMissingCLISaysSoOnTheTurn() async throws {
        let cli = try FakeChatCLI("exit 0\n")
        let conversation = ChatConversation(id: "chat-none", agent: .claude, title: "none",
                                            cwd: cli.folder.path(percentEncoded: false), model: "", createdAt: 0)
        let environment = ChatSessionEnvironment(program: { _ in nil })
        let session = ChatSession(conversation: conversation, environment: environment)
        await session.send("hi")
        let done = await session.snapshot
        #expect(done.error == "claude_not_found")
        #expect(FakeChatCLI.lastReply(done)?.error == "claude_not_found")
        #expect(!done.live.busy)
    }

    @Test func anApprovalWaitsForTheAnswerAndSendsIt() async throws {
        let cli = try FakeChatCLI("""
        while IFS= read -r line; do
          printf '%s\\n' "$line" >> "$log"
          case "$line" in
            *control_response*) echo '{"type":"result","subtype":"success","session_id":"0f0f-2"}' ;;
            *'"type":"user"'*)
              echo '{"type":"control_request","request_id":"r1","request":{"subtype":"can_use_tool",\
        "tool_name":"Bash","input":{"command":"ls"}}}'
              ;;
          esac
        done
        """)
        let session = cli.session()
        await session.send("list files")
        let asking = await FakeChatCLI.eventually(session) { !$0.approvals.isEmpty }
        #expect(asking.approvals.first?.tool == "Bash")
        #expect(asking.live.busy)
        await session.answer(.string("r1"), with: ChatApprovalAnswer(decision: .allow))
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy }
        #expect(done.approvals.isEmpty)
        #expect(cli.received.contains("control_response"))
        #expect(cli.received.contains(#""behavior":"allow""#))
        await session.stop()
    }

    @Test func interruptingAsksTheCLIToStopTheTurn() async throws {
        let cli = try FakeChatCLI("""
        while IFS= read -r line; do
          printf '%s\\n' "$line" >> "$log"
          case "$line" in
            *'"subtype":"interrupt"'*) echo '{"type":"result","subtype":"error_during_execution"}' ;;
            *'"type":"user"'*) echo '{"type":"system","subtype":"init","session_id":"0f0f-3"}' ;;
          esac
        done
        """)
        let session = cli.session()
        await session.send("long task")
        _ = await FakeChatCLI.eventually(session) { $0.conversation.sessionId == "0f0f-3" }
        await session.interrupt()
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy }
        #expect(FakeChatCLI.lastReply(done)?.interrupted == true)
        await session.stop()
    }

    @Test func stoppingEndsTheProcess() async throws {
        let cli = try FakeChatCLI(Self.claudeTurn)
        let session = cli.session()
        await session.send("hi")
        _ = await FakeChatCLI.eventually(session) { !$0.live.busy }
        let pid = try #require(cli.pid)
        await session.stop()
        let running = await session.snapshot.isRunning
        #expect(!running)
        #expect(await Self.ended(pid))
    }

    @Test func aHiddenIdleChatStopsByItself() async throws {
        let cli = try FakeChatCLI(Self.claudeTurn)
        let session = cli.session(idleStop: .milliseconds(200))
        await session.send("hi")
        let stopped = await FakeChatCLI.eventually(session) { !$0.live.busy && !$0.isRunning }
        #expect(!stopped.isRunning)
        #expect(FakeChatCLI.replyText(stopped) == "hello")
    }

    @Test func aShownChatKeepsItsProcess() async throws {
        let cli = try FakeChatCLI(Self.claudeTurn)
        let session = cli.session(idleStop: .milliseconds(100))
        await session.show()
        await session.send("hi")
        _ = await FakeChatCLI.eventually(session) { !$0.live.busy }
        try await Task.sleep(for: .milliseconds(400))
        #expect(await session.snapshot.isRunning)
        await session.stop()
    }

    private static func ended(_ pid: Int32) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: FakeChatCLI.timeout)
        while Darwin.kill(pid, 0) == 0, clock.now < deadline {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return Darwin.kill(pid, 0) != 0
    }
}
