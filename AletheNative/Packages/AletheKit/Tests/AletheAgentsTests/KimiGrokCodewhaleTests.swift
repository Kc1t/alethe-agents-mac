@testable import AletheAgents
import Testing

@Suite struct KimiGrokCodewhaleTests {
    private let kimi = AgentKind(rawValue: "kimi")
    private let grok = AgentKind(rawValue: "grok")
    private let codewhale = AgentKind(rawValue: "codewhale")
    private let registry = AgentRegistry.builtin
    private let everything = InstallToolchain(node: "22.1.0", npm: true, brew: true)

    @Test func theThreeAgentsComeAfterKiroAndBeforeTheShell() {
        let names = registry.kinds.map(\.rawValue)
        #expect(Array(names.suffix(5)) == ["kiro", "kimi", "grok", "codewhale", "shell"])
    }

    @Test func theyUseTheWindowsNamesCommandsAndFlags() {
        #expect(registry.descriptor(for: kimi)?.displayName == "Kimi Code")
        #expect(registry.descriptor(for: grok)?.displayName == "Grok Build")
        #expect(registry.descriptor(for: codewhale)?.displayName == "Codewhale")
        #expect(registry.descriptor(for: kimi)?.cliCommand == "kimi")
        #expect(registry.descriptor(for: grok)?.cliCommand == "grok")
        #expect(registry.descriptor(for: codewhale)?.cliCommand == "codewhale")
        #expect(registry.descriptor(for: kimi)?.unrestrictedFlag == "--yolo")
        #expect(registry.descriptor(for: grok)?.unrestrictedFlag == "--yolo")
        #expect(registry.descriptor(for: codewhale) != nil)
        #expect(registry.descriptor(for: codewhale)?.unrestrictedFlag == nil, "Full Access is a setting inside its TUI")
        #expect(registry.parse("Grok") == grok)
    }

    @Test func theyInstallWithTheWindowsNpmPackagesOnly() {
        let commands = [kimi, grok, codewhale].map { kind in
            AgentInstallCatalog.methods(for: kind, toolchain: everything).map(\.command)
        }
        #expect(commands == [
            ["npm install -g @moonshot-ai/kimi-code"],
            ["npm install -g @xai-official/grok"],
            ["npm install -g codewhale"],
        ])
        #expect(AgentInstallCatalog.entries[kimi]?.docsURL.absoluteString
            == "https://www.kimi.com/code/docs/en/kimi-code-cli/guides/getting-started.html")
        #expect(AgentInstallCatalog.entries[grok]?.docsURL.absoluteString == "https://docs.x.ai/build/overview")
        #expect(AgentInstallCatalog.entries[codewhale]?.docsURL.absoluteString == "https://codewhale.net/en")
        #expect(AgentInstallCatalog.needsNode(grok, toolchain: InstallToolchain()))
        #expect(AgentInstallCatalog.npmPackage(for: kimi) == "@moonshot-ai/kimi-code")
        #expect(AgentInstallCatalog.uninstallMethods(for: codewhale, toolchain: everything).map(\.command)
            == ["npm uninstall -g codewhale"])
    }

    @Test func grokResumesWithResumeAndDropsStaleFlags() {
        let resumed = AgentArguments.build(for: grok, base: ["--continue", "--resume", "old", "--yolo"],
                                           sessionID: "grok-pane")
        #expect(resumed.arguments == ["--resume", "grok-pane", "--yolo"])
        #expect(resumed.sessionID == "grok-pane" && !resumed.createdSession)
        let fresh = AgentArguments.build(for: grok,
                                         base: ["--continue", "-c", "-s", "old", "--session-id", "x", "--yolo"])
        #expect(fresh.arguments == ["--yolo"])
        #expect(fresh.sessionID == nil)
    }

    @Test func codewhaleResumesWithTheResumeSubcommand() {
        let resumed = AgentArguments.build(for: codewhale, base: ["resume", "old", "--model", "auto"],
                                           sessionID: "whale-pane")
        #expect(resumed.arguments == ["resume", "whale-pane", "--model", "auto"])
        #expect(resumed.sessionID == "whale-pane")
        let fresh = AgentArguments.build(for: codewhale, base: ["--continue", "--resume", "stale"])
        #expect(fresh.arguments.isEmpty)
        #expect(fresh.sessionID == nil)
        #expect(AgentArguments.build(for: codewhale, base: ["resume", "--last", "-r", "x", "-c"]).arguments.isEmpty)
    }

    @Test func kimiHasNoResumeAndKeepsItsArguments() {
        let launch = AgentArguments.build(for: kimi, base: ["--yolo"], sessionID: "ignored")
        #expect(launch.arguments == ["--yolo"])
        #expect(launch.sessionID == nil)
    }

    @Test func grokInstallerFolderIsSearched() {
        let resolver = LauncherResolver(environment: ["PATH": "/usr/bin"], homeDirectory: "/Users/someone",
                                        isExecutable: { _ in false }, listDirectory: { _ in [] })
        #expect(resolver.searchDirectories().contains("/Users/someone/.grok/bin"))
    }

    @Test func grokAndCodewhaleListTheirModelsAndKimiDoesNot() {
        #expect(ModelDiscovery.listsModels(grok))
        #expect(ModelDiscovery.listsModels(codewhale))
        #expect(!ModelDiscovery.listsModels(kimi), "Kimi uses the account's default model")
        #expect(ModelDiscovery.modelFlag(for: grok) == nil, "Windows passes no model flag to them")
    }
}
