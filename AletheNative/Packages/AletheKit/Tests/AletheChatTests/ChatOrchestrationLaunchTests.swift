import AletheChat
import Foundation
import Testing

private func options(_ agent: ChatAgent, folder: String) -> ChatLaunchOptions {
    ChatLaunchOptions(conversation: ChatConversation(id: "c_1", agent: agent, title: "", cwd: folder,
                                                     model: "", createdAt: 1))
}

@Suite struct ChatOrchestrationLaunchTests {
    @Test func codexGetsTheAletheServerAheadOfTheAppServer() throws {
        let folder = FileManager.default.temporaryDirectory.path
        var codex = options(.codex, folder: folder)
        codex.codexConfig = ["-c", #"mcp_servers.alethe.command="helper""#]
        #expect(try ChatLaunch.arguments(for: codex)
            == ["-c", #"mcp_servers.alethe.command="helper""#, "app-server", "--stdio"])
        #expect(try ChatLaunch.arguments(for: options(.codex, folder: folder)) == ChatLaunch.codexArguments)
    }

    @Test func claudeGetsTheConfigFileAndChromeStaysOffByDefault() throws {
        let folder = FileManager.default.temporaryDirectory
        let file = folder.appending(path: "chat-mcp-\(UUID().uuidString).json")
        try Data("{}".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        var claude = options(.claude, folder: folder.path)
        claude.mcpConfigs = [file.path]
        let arguments = try ChatLaunch.arguments(for: claude)
        #expect(arguments.contains("--mcp-config"))
        #expect(arguments.last == file.path)
        #expect(!arguments.contains("--chrome"))
    }

    @Test func theDefaultEnvironmentGivesNoTools() async {
        let environment = ChatSessionEnvironment(program: { _ in nil })
        let given = await environment.tools(ChatConversation(id: "c", agent: .claude, title: "", cwd: "/",
                                                             model: "", createdAt: 1))
        #expect(given == ChatToolLaunch())
    }
}
