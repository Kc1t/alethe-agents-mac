import AletheChat
import Foundation

struct FakeChatCLI {
    static let timeout: Duration = .seconds(10)

    let folder: URL
    let log: URL
    let program: ChatProgram

    init(_ script: String) throws {
        let files = FileManager.default
        folder = files.temporaryDirectory.appending(path: "alethe-chat-\(UUID().uuidString)", directoryHint: .isDirectory)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        log = folder.appending(path: "input.log")
        let executable = folder.appending(path: "fake-cli")
        let body = """
        #!/bin/sh
        log="$ALETHE_FAKE_LOG"
        echo $$ > "$log.pid"
        printf '%s\\n' "$*" > "$log.args"

        """
        try (body + script).write(to: executable, atomically: true, encoding: .utf8)
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path(percentEncoded: false))
        let environment = ["PATH": "/usr/bin:/bin", "ALETHE_FAKE_LOG": log.path(percentEncoded: false)]
        program = ChatProgram(executable: executable, environment: environment)
    }

    var received: String { read(log) }

    var arguments: String { read(log.appendingPathExtension("args")) }

    var pid: Int32? { Int32(read(log.appendingPathExtension("pid")).trimmingCharacters(in: .whitespacesAndNewlines)) }

    func session(_ agent: ChatAgent = .claude, idleStop: Duration = .seconds(60)) -> ChatSession {
        let conversation = ChatConversation(id: "chat-test", agent: agent, title: "test",
                                            cwd: folder.path(percentEncoded: false), model: "", createdAt: 0)
        let program = program
        var environment = ChatSessionEnvironment(program: { _ in program })
        environment.idleStop = idleStop
        return ChatSession(conversation: conversation, environment: environment)
    }

    static func eventually(_ session: ChatSession,
                           _ condition: @Sendable (ChatSessionSnapshot) -> Bool) async -> ChatSessionSnapshot {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        var snapshot = await session.snapshot
        while !condition(snapshot), clock.now < deadline {
            try? await Task.sleep(for: .milliseconds(20))
            snapshot = await session.snapshot
        }
        return snapshot
    }

    static func lastReply(_ snapshot: ChatSessionSnapshot) -> ChatAssistantMessage? {
        guard case .assistant(let reply) = snapshot.conversation.messages.last else { return nil }
        return reply
    }

    static func replyText(_ snapshot: ChatSessionSnapshot) -> String {
        let blocks = lastReply(snapshot)?.blocks ?? []
        return blocks.compactMap { block -> String? in
            guard case .text(let text) = block else { return nil }
            return text.text
        }.joined()
    }

    private func read(_ url: URL) -> String {
        (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }
}
