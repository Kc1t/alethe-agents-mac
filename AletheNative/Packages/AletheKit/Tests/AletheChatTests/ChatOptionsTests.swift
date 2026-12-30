@testable import AletheChat
import Testing

@Suite("Chat options and slash commands")
struct ChatOptionsTests {
    private struct Command {
        var name: String
        var aliases: [String] = []

        var names: [String] { [name] + aliases }
    }

    private static let options = [
        ChatMenuOption(value: "default", label: "Ask first", detail: "Asks before editing files"),
        ChatMenuOption(value: "plan", label: "Plan only", detail: "Reads and proposes"),
        ChatMenuOption(value: "bypassPermissions", label: "Full access", detail: "Runs any tool"),
    ]

    @Test func claudeModelsComeFromTheCatalogWithoutTheirPrefix() {
        var opus = ChatCatalogModel(value: "opus", displayName: "Claude Opus")
        opus.description = "Most capable"
        let options = ChatOptions.claudeModels([opus, ChatCatalogModel(value: "haiku", displayName: "Haiku")])
        #expect(options.map(\.label) == ["Opus", "Haiku"])
        #expect(options.map(\.detail) == ["Most capable", "haiku"])
        #expect(ChatOptions.including("claude-x[1m]", in: options).last?.value == "claude-x[1m]")
        #expect(ChatOptions.including("claude-opus-4-1", in: options).last?.label == "Opus 4.1")
        #expect(ChatOptions.including("opus", in: options).count == 2)
        #expect(ChatOptions.including("", in: options).count == 2)
    }

    @Test func effortLevelsFollowTheModelTheCLIListed() {
        var opus = ChatCatalogModel(value: "opus", displayName: "Opus")
        opus.resolvedModel = "claude-opus-5"
        opus.supportedEffortLevels = ["low", "high"]
        let plain = ChatCatalogModel(value: "haiku", displayName: "Haiku")
        #expect(ChatOptions.claudeEfforts(model: "opus", catalog: nil) == ChatOptions.claudeFallbackEfforts)
        #expect(ChatOptions.claudeEfforts(model: "claude-opus-5[1m]", catalog: [opus]) == ["low", "high"])
        #expect(ChatOptions.claudeEfforts(model: "OPUS", catalog: [opus]) == ["low", "high"])
        #expect(ChatOptions.claudeEfforts(model: "haiku", catalog: [plain]).isEmpty)
        #expect(ChatOptions.claudeEfforts(model: "sonnet", catalog: [opus]) == ChatOptions.claudeFallbackEfforts)
    }

    @Test func anOptionIsPickedByItsNameOrTheOnlyMatch() {
        #expect(ChatOptions.match(Self.options, "").count == 3)
        #expect(ChatOptions.match(Self.options, "ACCESS").map(\.value) == ["bypassPermissions"])
        #expect(ChatOptions.match(Self.options, "edit").map(\.value) == ["default"])
        #expect(ChatOptions.pick(Self.options, "plan only")?.value == "plan")
        #expect(ChatOptions.pick(Self.options, "full")?.value == "bypassPermissions")
        #expect(ChatOptions.pick(Self.options, "s") == nil)
        #expect(ChatOptions.pick(Self.options, " ") == nil)
    }

    @Test func aSlashOpensTheCommandListUntilASpace() {
        #expect(ChatSlash.query("/mo") == "mo")
        #expect(ChatSlash.query("/")?.isEmpty == true)
        #expect(ChatSlash.query("/model op") == nil)
        #expect(ChatSlash.query("hi /mo") == nil)
        #expect(ChatSlash.argument("/model op") == ChatSlashCall(name: "model", value: "op"))
        #expect(ChatSlash.argument("/model ") == ChatSlashCall(name: "model", value: ""))
        #expect(ChatSlash.argument("/model\top") == nil)
        #expect(ChatSlash.argument("/model a\nb") == nil)
        #expect(ChatSlash.call("  /rename  My chat  ") == ChatSlashCall(name: "rename", value: "My chat"))
        #expect(ChatSlash.call("/plan") == ChatSlashCall(name: "plan", value: ""))
        #expect(ChatSlash.call("plan") == nil)
        #expect(ChatSlash.call("/ x") == nil)
    }

    @Test func commandsThatStartWithTheQueryComeFirst() {
        let commands = [Command(name: "compact"), Command(name: "mcp", aliases: ["agents", "help"]),
                        Command(name: "model"), Command(name: "permissions", aliases: ["mode"])]
        #expect(ChatSlash.match(commands, "mo", names: \.names).map(\.name) == ["model", "permissions"])
        #expect(ChatSlash.match(commands, "p", names: \.names).map(\.name) == ["permissions", "compact", "mcp"])
        #expect(ChatSlash.find(commands, "HELP", names: \.names)?.name == "mcp")
        #expect(ChatSlash.find(commands, "nope", names: \.names) == nil)
    }

    @Test func agentCommandsLeaveOutLocalHiddenAndTerminalOnlyOnes() {
        let listed = ["review", "model", "_hidden", "doctor", "compact", "resume", "rewind", "export"].map {
            ChatCatalogCommand(name: $0, description: "")
        }
        let chat = ChatSlash.agentCommands(listed, local: ["model"], terminal: false).map(\.name)
        let all = ChatSlash.agentCommands(listed, local: ["model"], terminal: true).map(\.name)
        #expect(chat.allSatisfy { !ChatSlash.terminalOnly.contains($0) })
        #expect(all.filter { !ChatSlash.terminalOnly.contains($0) } == chat)
        #expect(all.contains("doctor") && !all.contains("model"))
        #expect(chat.contains("review") && chat.contains("compact"))
    }
}
