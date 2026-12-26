import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite("Codex chat session with a scripted CLI")
struct ChatCodexSessionTests {
    private static let codexTurn = """
    while IFS= read -r line; do
      printf '%s\\n' "$line" >> "$log"
      case "$line" in
        *'"method":"thread/start"'*) echo '{"id":2,"result":{"thread":{"id":"thread-1"},"model":"gpt-5-codex"}}' ;;
        *'"method":"turn/start"'*)
          echo '{"method":"turn/started","params":{"turn":{"id":"turn-1"}}}'
          echo '{"id":7,"method":"item/commandExecution/requestApproval","params":{"command":"rm -rf build"}}'
          ;;
        *'"decision":"accept"'*)
          echo '{"method":"item/completed","params":{"item":{"type":"agentMessage","id":"m1","text":"done"}}}'
          echo '{"method":"turn/completed","params":{"turn":{"id":"turn-1","status":"completed"}}}'
          ;;
      esac
    done
    """

    @Test func aCodexTurnOpensTheThreadAndAnswersTheApproval() async throws {
        let cli = try FakeChatCLI(Self.codexTurn)
        let session = cli.session(.codex)
        await session.send("clean the build")
        let asking = await FakeChatCLI.eventually(session) { !$0.approvals.isEmpty }
        #expect(asking.conversation.sessionId == "thread-1")
        #expect(asking.conversation.resolvedModel == "gpt-5-codex")
        #expect(asking.approvals.first?.detail == "rm -rf build")
        await session.answer(.number(7), with: ChatApprovalAnswer(decision: .allow))
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy }
        #expect(FakeChatCLI.replyText(done) == "done")
        #expect(cli.arguments.contains("app-server --stdio"))
        let lines = cli.received.split(separator: "\n").map(String.init)
        #expect(lines.first?.contains(#""method":"initialize""#) == true)
        #expect(lines.contains { $0.contains(#""method":"turn/start""#) && $0.contains(#""threadId":"thread-1""#) })
        #expect(lines.contains { $0.contains(#""id":7"#) && $0.contains(#""decision":"accept""#) })
        await session.stop()
    }

    @Test func aThreadThatDoesNotOpenFailsTheTurn() async throws {
        let cli = try FakeChatCLI("""
        while IFS= read -r line; do
          case "$line" in
            *'"method":"thread/start"'*) echo '{"id":2,"error":{"message":"not signed in"}}' ;;
          esac
        done
        """)
        let session = cli.session(.codex)
        await session.send("hi")
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy }
        #expect(done.error == "not signed in")
        #expect(FakeChatCLI.lastReply(done)?.error == "not signed in")
        #expect(!done.isRunning)
    }
}
