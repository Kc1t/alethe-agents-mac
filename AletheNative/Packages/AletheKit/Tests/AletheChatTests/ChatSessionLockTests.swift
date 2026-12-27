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
          echo '{"type":"system","subtype":"init","session_id":"10c4-1","model":"claude-opus"}'
          echo '{"type":"assistant","message":{"content":[{"type":"text","text":"hello"}]}}'
          echo '{"type":"result","subtype":"success","session_id":"10c4-1","duration_ms":5}'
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
        #expect(released.conversation.sessionId == "10c4-1")
        #expect(!(await session.send("second")))
        #expect(await session.snapshot.conversation.messages.count == first.conversation.messages.count)

        await session.reclaim()
        #expect(await session.snapshot.conversation.openedInTerminalAt == nil)
        #expect(await session.send("second"))
        let again = await FakeChatCLI.eventually(session) { !$0.live.busy }
        #expect(again.conversation.messages.count == first.conversation.messages.count + 2)
        #expect(cli.arguments.contains("--resume 10c4-1"))
        await session.stop()
    }

    private static let halfTurn = """
    while IFS= read -r line; do
      case "$line" in
        *'"type":"user"'*)
          echo '{"type":"system","subtype":"init","session_id":"lock-2","model":"claude-opus"}'
          echo '{"type":"assistant","message":{"content":[{"type":"text","text":"partial"}]}}'
          ;;
      esac
    done
    """

    private static func started(_ cli: FakeChatCLI) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while clock.now < deadline {
            if cli.pid != nil { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return false
    }

    @Test func aConversationInATerminalDoesNotStartItsOwnProcess() async throws {
        let control = try FakeChatCLI("sleep 5\n")
        let open = control.session(.codex)
        await open.open()
        #expect(await Self.started(control))
        await open.stop()

        let cli = try FakeChatCLI("sleep 5\n")
        let session = cli.session(.codex)
        await session.release()
        await session.open()
        try await Task.sleep(for: .milliseconds(300))
        #expect(!(await session.snapshot.isRunning))
        #expect(cli.pid == nil)
    }

    @Test func releasingDuringATurnLocksAtOnceAndClosesTheReply() async throws {
        let cli = try FakeChatCLI(Self.halfTurn)
        let session = cli.session()
        await session.send("start")
        _ = await FakeChatCLI.eventually(session) { FakeChatCLI.replyText($0) == "partial" }
        await session.release()
        let released = await session.snapshot
        #expect(released.conversation.openedInTerminalAt != nil)
        #expect(!released.live.busy)
        #expect(!released.isRunning)
        #expect(FakeChatCLI.lastReply(released)?.endedAt != nil)
        #expect(!(await session.send("more")))
        #expect(!(await session.release()))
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
