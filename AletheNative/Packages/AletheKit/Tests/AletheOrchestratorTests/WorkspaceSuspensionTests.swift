import AletheIntegrations
@testable import AletheOrchestrator
import Testing

@MainActor
private func suspend(_ host: FakeWorkspace, _ arguments: OrderedJSONObject) async throws -> OrderedJSONObject {
    let reply = try await WorkspaceControl(host: host)
        .callTool(name: "alethe_suspend_terminals", arguments: arguments, planner: "me")
    return try #require(reply.objectValue)
}

private func reasons(_ reply: OrderedJSONObject) -> [String: String] {
    Dictionary(uniqueKeysWithValues: (reply["skipped"]?.arrayValue ?? []).compactMap { entry in
        guard let id = entry.objectValue?["terminalId"]?.stringValue,
              let reason = entry.objectValue?["reason"]?.stringValue else { return nil }
        return (id, reason)
    })
}

@MainActor
private func host(_ terminals: [ControlledTerminal]) -> FakeWorkspace {
    FakeWorkspace([ControlledProject(id: "p", name: "Shop", folder: "/code/shop", terminals: terminals)])
}

@MainActor
@Suite struct WorkspaceSuspensionTests {
    @Test func theLongestIdleGoFirst() async throws {
        let host = host([.idle("recent", quiet: 20), .idle("oldest", quiet: 300), .idle("old", quiet: 90)])
        let reply = try await suspend(host, ["oldest": 2])
        #expect(host.suspended == ["oldest", "old"])
        #expect(reply["freedMB"] == 600)
        #expect(reply["skipped"]?.arrayValue?.isEmpty == true)
    }

    @Test func protectedTerminalsAreSkippedWithTheReason() async throws {
        typealias Refusal = SuspensionPlan.Refusal
        let host = host([
            .idle("me", quiet: 900),
            .idle("shell", quiet: 800).with { $0.isShell = true },
            .idle("working", quiet: 700).with { $0.activity = .working },
            .idle("asking", quiet: 600).with { $0.activity = .needsInput },
            .idle("shown", quiet: 500).with { $0.isVisible = true },
            .idle("fresh", quiet: 450).with { $0.ageSeconds = 30 },
            .idle("lead", quiet: 400).with { $0.liveWorkers = 1 },
            .idle("server", quiet: 300).with { $0.runsBackgroundCommand = true },
            .idle("unread", quiet: 250).with { $0.hasPendingMessage = true },
            .idle("lost", quiet: 200),
            .idle("free", quiet: 100),
            .idle("recent", quiet: 2),
        ])
        host.unresumable = ["lost"]
        let reply = try await suspend(host, ["oldest": 20])
        #expect(host.suspended == ["free"])
        let expected: [String: Refusal] = [
            "me": .caller, "shell": .shell, "working": .working, "asking": .needsInput, "shown": .onScreen,
            "fresh": .justStarted, "lead": .workers, "server": .backgroundCommand, "lost": .notResumable,
            "recent": .recent, "unread": .pendingMessage,
        ]
        #expect(reasons(reply) == expected.mapValues(\.rawValue))
    }

    @Test func theIdleTimeCanBeChosen() async throws {
        let host = host([.idle("a", quiet: 8), .idle("b", quiet: 4)])
        _ = try await suspend(host, ["oldest": 5, "idleMinutes": 5])
        #expect(host.suspended == ["a"])
    }

    @Test func chosenTerminalsIgnoreTheIdleTimeButKeepTheProtections() async throws {
        let host = host([.idle("a", quiet: 1), .idle("b").with { $0.activity = .working }, .idle("c")])
        let reply = try await suspend(host, ["terminalIds": ["a", "b"]])
        #expect(host.suspended == ["a"])
        #expect(reasons(reply)["b"] == SuspensionPlan.Refusal.working.rawValue)
    }

    @Test func anAgentThatWakesMeanwhileIsLeftAlone() async throws {
        let host = host([.idle("a")])
        host.onRead = { host in
            if host.reads == 2 { host.change("a") { $0.activity = .working } }
        }
        let reply = try await suspend(host, ["oldest": 1])
        #expect(host.suspended.isEmpty)
        #expect(reasons(reply)["a"] == SuspensionPlan.Refusal.working.rawValue)
    }

    @Test func theRequestMustSayWhich() async {
        for arguments: OrderedJSONObject in [[:], ["oldest": 1, "terminalIds": ["a"]], ["oldest": 0]] {
            await #expect(throws: OrchestratorToolError.self) { _ = try await suspend(host([.idle("a")]), arguments) }
        }
    }

    @Test func onlyAgentCommandsCountAsBackgroundWork() {
        let servers = ["node /opt/mcp/server.js", "bash -c mcp-server", "npm exec something"]
        #expect(!BackgroundCommand.isRunning(in: servers))
        let claude = "zsh -c source /Users/a/.claude/shell-snapshots/s.sh && npm run dev"
        #expect(BackgroundCommand.isRunning(in: servers + [claude]))
        #expect(BackgroundCommand.isRunning(in: ["zsh -lc npm run dev"]))
    }
}
