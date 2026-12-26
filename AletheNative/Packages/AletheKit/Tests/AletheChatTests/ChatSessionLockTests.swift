import AletheChat
import Foundation
import Testing

@Suite("A chat hands its session to a terminal and takes it back")
struct ChatSessionLockTests {
    private static let claudeTurn = """
    while IFS= read -r line; do
      printf '%s\\n' "$line" >> "$log"
      case "$line" in
        *'"type":"user"'*)
          echo '{"type":"system","subtype":"init","session_id":"lock-1","model":"claude-opus"}'
          echo '{"type":"assistant","message":{"content":[{"type":"text","text":"hello"}]}}'
          echo '{"type":"result","subtype":"success","session_id":"lock-1","duration_ms":5}'
          ;;
      esac
    done
    """

    @Test func releasingStopsTheProcessAndBlocksSendingUntilTakenBack() async throws {
        let cli = try FakeChatCLI(Self.claudeTurn)
        let session = cli.session()
        await session.send("first")
        let first = await FakeChatCLI.eventually(session) { !$0.live.busy }
        #expect(first.isRunning)

        await session.release()
        let released = await session.snapshot
        #expect(!released.isRunning)
        #expect(released.conversation.openedInTerminalAt != nil)
        #expect(released.conversation.sessionId == "lock-1")
        #expect(!(await session.send("second")))
        #expect(await session.snapshot.conversation.messages.count == first.conversation.messages.count)

        await session.reclaim()
        #expect(await session.snapshot.conversation.openedInTerminalAt == nil)
        #expect(await session.send("second"))
        let again = await FakeChatCLI.eventually(session) { !$0.live.busy }
        #expect(again.conversation.messages.count == first.conversation.messages.count + 2)
        #expect(cli.arguments.contains("--resume lock-1"))
        await session.stop()
    }

    @Test func aConversationInATerminalDoesNotStartItsOwnProcess() async throws {
        let cli = try FakeChatCLI("echo started >> \"$log\"\nsleep 5\n")
        let session = cli.session(.codex)
        await session.release()
        await session.open()
        #expect(!(await session.snapshot.isRunning))
        #expect(cli.received.isEmpty)
    }

    @Test func renamingKeepsANonEmptyTitle() async throws {
        let cli = try FakeChatCLI("exit 0\n")
        let session = cli.session()
        await session.rename("  Parser fix ")
        #expect(await session.snapshot.conversation.title == "Parser fix")
        await session.rename("   ")
        #expect(await session.snapshot.conversation.title == "Parser fix")
    }
}
