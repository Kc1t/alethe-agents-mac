import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite("Chat queue steering with a scripted CLI")
struct ChatQueueSteeringTests {
    private static let uuid = #"uuid=$(printf '%s' "$line" | sed -n 's/.*"uuid":"\([^"]*\)".*/\1/p')"#
    private static let result = #"echo '{"type":"result","subtype":"success","session_id":"0f0f-3"}'"#
    private static let replay =
        #"echo '{"type":"user","isReplay":true,"uuid":"'"$uuid"'","message":{"role":"user","content":"x"}}'"#
    private static let onIt = #"echo '{"type":"assistant","message":{"content":[{"type":"text","text":"on it"}]}}'"#
    private static let working =
        #"echo '{"type":"assistant","message":{"content":[{"type":"text","text":"working"}]}}'"#

    private static func claude(afterSteer: String) -> String {
        """
        while IFS= read -r line; do
          printf '%s\\n' "$line" >> "$log"
          case "$line" in
            *'"priority":"now"'*)
              \(uuid)
              read -r next
              printf '%s\\n' "$next" >> "$log"
              \(afterSteer)
              ;;
            *'"subtype":"interrupt"'*)
              echo '{"type":"result","subtype":"error_during_execution","session_id":"0f0f-3"}' ;;
            *'"text":"go"'*) \(working) ;;
            *'"text":"first"'*) \(working) ;;
          esac
        done
        """
    }

    private static let codexRefusing = """
    while IFS= read -r line; do
      printf '%s\\n' "$line" >> "$log"
      case "$line" in
        *'"method":"thread/start"'*) echo '{"id":2,"result":{"thread":{"id":"thread-1"}}}' ;;
        *'"method":"turn/start"'*) echo '{"method":"turn/started","params":{"turn":{"id":"turn-1"}}}' ;;
        *'"method":"turn/steer"'*)
          id=$(printf '%s' "$line" | sed -n 's/.*"id":\\([0-9]*\\).*/\\1/p')
          echo '{"id":'"$id"',"error":{"code":-32600,"message":"no active turn"}}'
          ;;
      esac
    done
    """

    private static func texts(_ snapshot: ChatSessionSnapshot) -> [String] {
        snapshot.conversation.messages.compactMap { message in
            guard case .user(let user) = message else { return nil }
            return user.text
        }
    }

    private static func firstReplyEnded(_ snapshot: ChatSessionSnapshot) -> Bool {
        let replies = snapshot.conversation.messages.compactMap { message -> ChatAssistantMessage? in
            guard case .assistant(let reply) = message else { return nil }
            return reply
        }
        return replies.first?.endedAt != nil
    }

    private static func occurrences(_ text: String, in log: String) -> Int {
        log.components(separatedBy: text).count - 1
    }

    private static func steered(_ cli: FakeChatCLI) async throws -> ChatSession {
        let session = cli.session()
        await session.submit("go")
        await session.submit("also this")
        let queuedId = try #require(await session.snapshot.queued.first?.id)
        await session.sendQueuedNow(queuedId)
        return session
    }

    @Test func aResultBeforeClaudeReadsTheMessageKeepsTheTurnAndSendsItOnce() async throws {
        let late = "\(Self.result); sleep 0.4; \(Self.replay); \(Self.onIt); \(Self.result)"
        let cli = try FakeChatCLI(Self.claude(afterSteer: late))
        let session = try await Self.steered(cli)
        let held = await FakeChatCLI.eventually(session) { Self.firstReplyEnded($0) && !$0.steering.isEmpty }
        #expect(held.live.busy)
        #expect(held.queued.map(\.text) == ["also this"])
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy && $0.queued.isEmpty }
        #expect(Self.texts(done) == ["go", "also this"])
        #expect(FakeChatCLI.replyText(done) == "on it")
        #expect(Self.occurrences(#""text":"also this""#, in: cli.received) == 1)
        await session.stop()
    }

    @Test func aCommandStartedLaterAsksClaudeAgainToMoveIt() async throws {
        let started = #"echo '{"type":"system","subtype":"task_started","task_id":"t1"}'"#
        let again = #"read -r again; printf '%s\n' "$again" >> "$log""#
        let cli = try FakeChatCLI(Self.claude(afterSteer: "\(started); \(again); \(Self.replay); \(Self.result)"))
        let session = try await Self.steered(cli)
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy && $0.queued.isEmpty }
        #expect(Self.texts(done) == ["go", "also this"])
        #expect(Self.occurrences("background_tasks", in: cli.received) == 2)
        await session.stop()
    }

    @Test func stoppingATurnHeldOnlyForAHandedMessageWritesNothing() async throws {
        let cli = try FakeChatCLI(Self.claude(afterSteer: Self.result))
        let session = try await Self.steered(cli)
        _ = await FakeChatCLI.eventually(session) { Self.firstReplyEnded($0) && !$0.steering.isEmpty }
        await session.interrupt()
        let after = await session.snapshot
        #expect(!after.live.busy)
        #expect(after.steering.isEmpty)
        #expect(after.queued.map(\.text) == ["also this"])
        #expect(!cli.received.contains(#""subtype":"interrupt""#))
        await session.stop()
    }

    @Test func aMessageBeingHandedOverCannotBeRemoved() async throws {
        let cli = try FakeChatCLI(Self.claude(afterSteer: Self.result))
        let session = try await Self.steered(cli)
        let held = await FakeChatCLI.eventually(session) { !$0.steering.isEmpty }
        let queuedId = try #require(held.queued.first?.id)
        await session.unqueue(queuedId)
        #expect(await session.snapshot.queued.map(\.id) == [queuedId])
        await session.stop()
    }

    @Test func aStoppedTurnHoldsTheQueue() async throws {
        let cli = try FakeChatCLI(Self.claude(afterSteer: ""))
        let session = cli.session()
        await session.submit("first")
        await session.submit("second")
        await session.interrupt()
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy }
        #expect(done.queued.map(\.text) == ["second"])
        try await Task.sleep(for: .milliseconds(300))
        #expect(await session.snapshot.queued.map(\.text) == ["second"])
        #expect(Self.occurrences(#""text":"second""#, in: cli.received) == 0)
        await session.stop()
    }

    @Test func aSteerCodexRefusesStaysQueued() async throws {
        let cli = try FakeChatCLI(Self.codexRefusing)
        let session = cli.session(.codex)
        await session.submit("go")
        _ = await FakeChatCLI.eventually(session) { $0.live.turnId == "turn-1" }
        await session.submit("also this")
        let queuedId = try #require(await session.snapshot.queued.first?.id)
        await session.sendQueuedNow(queuedId)
        let after = await FakeChatCLI.eventually(session) { $0.steering.isEmpty }
        #expect(after.queued.map(\.id) == [queuedId])
        #expect(after.live.busy)
        #expect(cli.received.contains(#""method":"turn/steer""#))
        await session.stop()
    }
}
