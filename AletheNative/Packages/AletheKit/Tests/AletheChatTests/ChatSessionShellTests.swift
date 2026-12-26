import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite("Chat session shell runs and controls")
struct ChatSessionShellTests {
    private static let echoTurns = """
    while IFS= read -r line; do
      printf '%s\\n' "$line" >> "$log"
      case "$line" in
        *'"type":"user"'*)
          echo '{"type":"assistant","message":{"content":[{"type":"text","text":"seen"}]}}'
          echo '{"type":"result","subtype":"success","duration_ms":5}'
          ;;
        *'"subtype":"mcp_status"'*)
          id=$(printf '%s' "$line" | sed -n 's/.*"request_id":"\\([^"]*\\)".*/\\1/p')
          printf '{"type":"control_response","response":{"subtype":"success","request_id":"%s",' "$id"
          echo '"response":{"mcpServers":[{"name":"files","status":"connected","config":{"type":"stdio"}}]}}}'
          ;;
      esac
    done
    """

    private static func session(_ cli: FakeChatCLI, shellTimeout: Duration = .seconds(30)) -> ChatSession {
        let conversation = ChatConversation(id: "chat-shell", agent: .claude, title: "shell",
                                            cwd: cli.folder.path(percentEncoded: false), model: "", createdAt: 0)
        let program = cli.program
        var environment = ChatSessionEnvironment(program: { _ in program })
        let shell = ChatProgram(executable: URL(filePath: "/bin/sh"),
                                environment: ["PATH": "/usr/bin:/bin", "HOME": "/var/empty", "ENV": "/dev/null"])
        environment.shell = { shell }
        environment.shellTimeout = shellTimeout
        return ChatSession(conversation: conversation, environment: environment)
    }

    private static func shell(_ snapshot: ChatSessionSnapshot) -> ChatShellRun? {
        guard case .user(let message) = snapshot.conversation.messages.last else { return nil }
        return message.shell
    }

    @Test func aBangLineRunsInTheChatFolderWithoutTheAgent() async throws {
        let cli = try FakeChatCLI(Self.echoTurns)
        let session = Self.session(cli)
        #expect(await session.send("!pwd"))
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy }
        #expect(Self.shell(done)?.status == .done)
        #expect(Self.shell(done)?.output?.hasSuffix(cli.folder.lastPathComponent) == true)
        #expect(!done.isRunning)
        #expect(cli.received.isEmpty)
    }

    @Test func theNextPromptCarriesWhatTheCommandPrinted() async throws {
        let cli = try FakeChatCLI(Self.echoTurns)
        let session = Self.session(cli)
        await session.send("!echo printed")
        _ = await FakeChatCLI.eventually(session) { !$0.live.busy }
        await session.send("what did it print?")
        _ = await FakeChatCLI.eventually(session) { !$0.live.busy && FakeChatCLI.replyText($0) == "seen" }
        #expect(cli.received.contains("Before this message I ran these commands in this folder:"))
        #expect(cli.received.contains("$ echo printed"))
        await session.stop()
    }

    @Test func stoppingTheChatEndsARunningCommandWithoutAReply() async throws {
        let cli = try FakeChatCLI(Self.echoTurns)
        let session = Self.session(cli)
        let sending = Task { await session.send("!sleep 30") }
        _ = await FakeChatCLI.eventually(session) { Self.shell($0)?.status == .running }
        await session.stop()
        _ = await sending.value
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy }
        #expect(Self.shell(done)?.status == .cancelled)
        #expect(done.conversation.messages.count == 1)
    }

    @Test func aMessageQueuedDuringACommandGoesWhenItEnds() async throws {
        let cli = try FakeChatCLI(Self.echoTurns)
        let session = Self.session(cli)
        let running = Task { await session.submit("!sleep 0.3") }
        _ = await FakeChatCLI.eventually(session) { Self.shell($0)?.status == .running }
        await session.submit("after the command")
        #expect(await session.snapshot.queued.count == 1)
        let done = await FakeChatCLI.eventually(session) { $0.queued.isEmpty && FakeChatCLI.replyText($0) == "seen" }
        #expect(cli.received.contains("after the command"))
        #expect(done.queued.isEmpty)
        await running.value
        await session.stop()
    }

    @Test func handingTheSessionToATerminalEndsARunningCommandWithoutAReply() async throws {
        let cli = try FakeChatCLI(Self.echoTurns)
        let session = Self.session(cli)
        let sending = Task { await session.send("!sleep 30") }
        _ = await FakeChatCLI.eventually(session) { Self.shell($0)?.status == .running }
        #expect(await session.release())
        _ = await sending.value
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy }
        #expect(Self.shell(done)?.status == .cancelled)
        #expect(done.conversation.messages.count == 1)
        #expect(done.conversation.openedInTerminalAt != nil)
    }

    @Test func interruptEndsARunningCommand() async throws {
        let cli = try FakeChatCLI(Self.echoTurns)
        let session = Self.session(cli)
        let sending = Task { await session.send("!sleep 30") }
        _ = await FakeChatCLI.eventually(session) { Self.shell($0)?.status == .running }
        await session.interrupt()
        _ = await sending.value
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy }
        #expect(Self.shell(done)?.status == .cancelled)
    }

    @Test func aCommandThatRunsTooLongStopsAfterTheLimit() async throws {
        let cli = try FakeChatCLI(Self.echoTurns)
        let session = Self.session(cli, shellTimeout: .seconds(1))
        await session.send("!sleep 30")
        let done = await FakeChatCLI.eventually(session) { !$0.live.busy }
        #expect(Self.shell(done)?.status == .timedOut)
    }

    @Test func theRunningChatReportsItsMcpServers() async throws {
        let cli = try FakeChatCLI(Self.echoTurns)
        let session = Self.session(cli)
        #expect(await session.mcpStatus() == nil)
        await session.open()
        let servers = try #require(await session.mcpStatus())
        #expect(servers.map(\.name) == ["files"])
        #expect(servers.first?.transport == "stdio")
        await session.stop()
    }
}
