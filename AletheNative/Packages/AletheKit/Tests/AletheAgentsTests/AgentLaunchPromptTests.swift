@testable import AletheAgents
import Testing

@Suite struct AgentLaunchPromptTests {
    private func command(_ kind: AgentKind, message: String, session: String? = nil) throws -> AgentCommand {
        try AgentLauncherTests.launcher(files: ["/opt/homebrew/bin/claude", "/opt/homebrew/bin/codex"]).command(
            for: AgentLaunchRequest(kind: kind, extraArguments: ["--model", "m"] + AgentLaunchPrompt.arguments(message),
                                    sessionID: session, unrestricted: true),
            makeSessionID: { "s-1" }
        )
    }

    @Test func theMessageStaysLastAfterTheUnrestrictedFlag() throws {
        let claude = try #require(command(.claude, message: "-it's\nmine").shellCommand)
        #expect(claude.hasSuffix("'--model' 'm' '--dangerously-skip-permissions' '--' '-it'\\''s\nmine'"))
        let codex = try #require(command(.codex, message: "go", session: "c-1").shellCommand)
        #expect(codex.contains("'resume' 'c-1' '--model' 'm'"))
        #expect(codex.hasSuffix(" '--' 'go'"))
    }

    @Test func aMessageThatLooksLikeAFlagIsKept() throws {
        #expect(try command(.claude, message: "-c").shellCommand?.hasSuffix("'--' '-c'") == true)
    }

    @Test func theMessageIsLeftOutOfTheLog() throws {
        let logged = try command(.claude, message: "private words").loggedCommand
        #expect(!logged.contains("private"))
        #expect(logged.hasSuffix("[prompt]"))
        #expect(logged.contains("'--model' 'm'"))
    }
}
