import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite("Chat queue with a scripted CLI")
struct ChatQueueSessionTests {
    private static let uuid = #"uuid=$(printf '%s' "$line" | sed -n 's/.*"uuid":"\([^"]*\)".*/\1/p')"#
    private static let result = #"echo '{"type":"result","subtype":"success","session_id":"0f0f-3"}'"#

    private static let slowClaude = """
    while IFS= read -r line; do
      printf '%s\\n' "$line" >> "$log"
      case "$line" in
        *'"text":"first"'*) sleep 0.4; \(result) ;;
        *'"type":"user"'*) \(result) ;;
      esac
    done
    """

    private static let steeringClaude = """
    while IFS= read -r line; do
      printf '%s\\n' "$line" >> "$log"
      case "$line" in
        *'"priority":"now"'*)
          read -r next
          printf '%s\\n' "$next" >> "$log"
          \(uuid)
          echo '{"type":"user","isReplay":true,"uuid":"'"$uuid"'","message":{"role":"user","content":"x"}}'
          echo '{"type":"assistant","message":{"content":[{"type":"text","text":"on it"}]}}'
          \(result)
          ;;
        *'"text":"go"'*) echo '{"type":"assistant","message":{"content":[{"type":"text","text":"working"}]}}' ;;
      esac
    done
    """

    private static let crashingClaude = """
    while IFS= read -r line; do
      printf '%s\\n' "$line" >> "$log"
      case "$line" in
        *'"priority":"now"'*) exit 1 ;;
        *'"text":"go"'*) ;;
        *'"type":"user"'*) \(result) ;;
      esac
    done
    """

    private static let steeringCodex = """
    while IFS= read -r line; do
      printf '%s\\n' "$line" >> "$log"
      case "$line" in
        *'"method":"thread/start"'*) echo '{"id":2,"result":{"thread":{"id":"thread-1"}}}' ;;
        *'"method":"turn/start"'*) echo '{"method":"turn/started","params":{"turn":{"id":"turn-1"}}}' ;;
        *'"method":"turn/steer"'*)
          id=$(printf '%s' "$line" | sed -n 's/.*"id":\\([0-9]*\\).*/\\1/p')
          echo '{"id":'"$id"',"result":{"turnId":"turn-1"}}'
          echo '{"method":"item/completed","params":{"item":{"type":"agentMessage","id":"m1","text":"steered"}}}'
          echo '{"method":"turn/completed","params":{"turn":{"id":"turn-1","status":"completed"}}}'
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

    private static func occurrences(_ text: String, in log: String) -> Int {
        log.components(separatedBy: text).count - 1
    }

    @Test func aMessageSentDuringATurnWaitsAndGoesWhenItEnds() async throws {
        let cli = try FakeChatCLI(Self.slowClaude)
        let session = cli.session()
        await session.submit("first")
        await session.submit("second")
        let waiting = await session.snapshot
        #expect(waiting.queued.map(\.text) == ["second"])
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy && $0.queued.isEmpty }
        #expect(Self.texts(done) == ["first", "second"])
        #expect(cli.received.contains(#""text":"second""#))
        await session.stop()
    }

    @Test func sendNowJoinsTheRunningClaudeTurnOnceClaudeReadsIt() async throws {
        let cli = try FakeChatCLI(Self.steeringClaude)
        let session = cli.session()
        await session.submit("go")
        await session.submit("also this")
        let queuedId = try #require(await session.snapshot.queued.first?.id)
        await session.sendQueuedNow(queuedId)
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy && $0.queued.isEmpty }
        #expect(Self.texts(done) == ["go", "also this"])
        #expect(done.steering.isEmpty)
        #expect(FakeChatCLI.replyText(done) == "on it")
        #expect(cli.received.contains("background_tasks"))
        await session.stop()
    }

    @Test func sendNowSteersTheRunningCodexTurn() async throws {
        let cli = try FakeChatCLI(Self.steeringCodex)
        let session = cli.session(.codex)
        await session.submit("go")
        _ = await FakeChatCLI.eventually(session) { $0.live.turnId == "turn-1" }
        await session.submit("also this")
        let queuedId = try #require(await session.snapshot.queued.first?.id)
        await session.sendQueuedNow(queuedId)
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy && $0.queued.isEmpty }
        #expect(Self.texts(done) == ["go", "also this"])
        #expect(FakeChatCLI.replyText(done) == "steered")
        let steer = cli.received.split(separator: "\n").first { $0.contains(#""method":"turn/steer""#) }
        #expect(steer?.contains(#""expectedTurnId":"turn-1""#) == true)
        await session.stop()
    }

    @Test func slashCommandsAreNotHandedToTheRunningTurn() async throws {
        let cli = try FakeChatCLI(Self.steeringClaude)
        let session = cli.session()
        await session.submit("go")
        await session.submit("/compact")
        let queuedId = try #require(await session.snapshot.queued.first?.id)
        await session.sendQueuedNow(queuedId)
        let after = await session.snapshot
        #expect(after.queued.count == 1)
        #expect(after.steering.isEmpty)
        #expect(!cli.received.contains(#""priority":"now""#))
        await session.stop()
    }

    @Test func aMessageTheEndedProcessNeverReadGoesAsANormalTurn() async throws {
        let cli = try FakeChatCLI(Self.crashingClaude)
        let session = cli.session()
        await session.submit("go")
        await session.submit("also this")
        let queuedId = try #require(await session.snapshot.queued.first?.id)
        await session.sendQueuedNow(queuedId)
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy && $0.queued.isEmpty && $0.isRunning }
        #expect(Self.texts(done) == ["go", "also this"])
        #expect(Self.occurrences(#""text":"also this""#, in: cli.received) == 2)
        await session.stop()
    }

    @Test func removingAMessageTakesItOutOfTheQueue() async throws {
        let cli = try FakeChatCLI(Self.steeringClaude)
        let session = cli.session()
        await session.submit("go")
        await session.submit("later")
        let queuedId = try #require(await session.snapshot.queued.first?.id)
        await session.unqueue(queuedId)
        #expect(await session.snapshot.queued.isEmpty)
        await session.stop()
    }

    @Test func aQueueFromTheLastRunCanBeSentWhileIdle() async throws {
        let cli = try FakeChatCLI(Self.slowClaude)
        let conversation = ChatConversation(id: "chat-test", agent: .claude, title: "test",
                                            cwd: cli.folder.path(percentEncoded: false), model: "", createdAt: 0)
        let program = cli.program
        let environment = ChatSessionEnvironment(program: { _ in program })
        let session = ChatSession(conversation: conversation, environment: environment,
                                  queued: [ChatQueuedMessage(id: "q-1", text: "saved")])
        #expect(await session.snapshot.queued.map(\.id) == ["q-1"])
        await session.sendQueuedNow("q-1")
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy && $0.queued.isEmpty }
        #expect(Self.texts(done) == ["saved"])
        await session.stop()
    }
}
