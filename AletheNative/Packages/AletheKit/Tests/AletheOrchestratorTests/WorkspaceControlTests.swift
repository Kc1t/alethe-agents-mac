import AletheIntegrations
@testable import AletheOrchestrator
import Testing

private struct RecordingCore: OrchestratorToolHandler {
    func callTool(name: String, arguments: OrderedJSONObject, planner: String?) async throws -> OrderedJSON {
        ["core": .string(name)]
    }
}

@MainActor
private func control(_ host: FakeWorkspace) -> WorkspaceControl {
    let pace = WorkspaceControl.Pace(poll: .milliseconds(5), settle: .milliseconds(40), start: .milliseconds(60))
    return WorkspaceControl(host: host, pace: pace)
}

@MainActor
private func call(
    _ host: FakeWorkspace,
    _ name: String,
    _ arguments: OrderedJSONObject = [:]
) async throws -> OrderedJSONObject {
    let reply = try await control(host).callTool(name: name, arguments: arguments, planner: "me")
    return try #require(reply.objectValue)
}

@MainActor
private func refusal(
    _ host: FakeWorkspace,
    _ name: String,
    _ arguments: OrderedJSONObject = [:]
) async -> String {
    do {
        _ = try await call(host, name, arguments)
        return "accepted"
    } catch {
        return String(describing: error)
    }
}

private func workspace(_ terminals: [ControlledTerminal]) -> [ControlledProject] {
    [
        ControlledProject(id: "p1", name: "Shop", folder: "/code/shop", terminals: [.idle("me", quiet: 0)] + terminals),
        ControlledProject(id: "p2", name: "Site", folder: "/code/site"),
    ]
}

@MainActor
@Suite struct WorkspaceControlTests {
    @Test func theToolsAreOfferedOnlyWithAWorkspace() async throws {
        let core = RecordingCore()
        let off = PlannerToolRouter(core: core, workspace: nil)
        #expect(off.tools == OrchestratorMCP.tools)
        let missing = try await off.callTool(name: "alethe_terminals", arguments: [:], planner: "me")
        #expect(missing == ["core": "alethe_terminals"])

        let on = PlannerToolRouter(core: core, workspace: control(FakeWorkspace(workspace([]))))
        let names = Set(on.tools.arrayValue?.compactMap { $0.objectValue?["name"]?.stringValue } ?? [])
        #expect(names.isSuperset(of: WorkspaceControl.calls.keys))
        #expect(names.contains("alethe_delegate"))
        let status = try await on.callTool(name: "alethe_status", arguments: [:], planner: "me")
        #expect(status == ["core": "alethe_status"])
    }

    @Test func everyDescribedToolHasACallAndASchema() {
        let tools = WorkspaceControl.tools.arrayValue ?? []
        #expect(Set(tools.compactMap { $0.objectValue?["name"]?.stringValue }) == Set(WorkspaceControl.calls.keys))
        for tool in tools {
            #expect(tool.objectValue?.keys == ["name", "description", "inputSchema"])
        }
    }

    @Test func listingMarksTheCallerAndFiltersByProject() async throws {
        let host = FakeWorkspace(workspace([.idle("a")]))
        let all = try await call(host, "alethe_terminals")
        let projects = try #require(all["projects"]?.arrayValue)
        #expect(projects.count == 2)
        let terminals = projects.first?.objectValue?["terminals"]?.arrayValue
        #expect(terminals?.first?.objectValue?["you"] == true)
        #expect(terminals?.last?.objectValue?["you"] == nil)

        let one = try await call(host, "alethe_terminals", ["project": "site"])
        #expect(one["projects"]?.arrayValue?.first?.objectValue?["projectId"] == "p2")
    }

    @Test func openingResolvesTheProjectAndDefaultsToTheCallersAgent() async throws {
        let host = FakeWorkspace(workspace([]))
        for reference in ["p2", "SITE", "/code/site/"] {
            _ = try await call(host, "alethe_open_terminal", ["project": .string(reference), "message": "go"])
        }
        let message = AgentNotice.signed("go", project: "Shop")
        let request = OpenTerminalRequest(projectID: "p2", agent: "claude", message: message)
        #expect(host.opened == [request, request, request])
        #expect(message.hasPrefix("go\n\n[Sent through Alethe by the agent in \"Shop\""))

        #expect(await refusal(host, "alethe_open_terminal", ["project": "nope"]).contains("unknown project"))
        let editor = await refusal(host, "alethe_open_terminal", ["project": "p2", "agent": "vim"])
        #expect(editor.contains("unknown agent"))
        let flags = await refusal(host, "alethe_open_terminal", ["project": "p2", "model": "a --flag"])
        #expect(flags.contains("one word"))
        host.list.append(ControlledProject(id: "p3", name: "Site", folder: "/code/other"))
        #expect(await refusal(host, "alethe_open_terminal", ["project": "site"]).contains("pass the projectId"))
    }

    @Test func aProjectIsAddedOnce() async throws {
        let host = FakeWorkspace(workspace([]))
        #expect(try await call(host, "alethe_open_project", ["folder": "/code/api"])["created"] == true)
        #expect(try await call(host, "alethe_open_project", ["folder": "/code/api"])["created"] == false)
        #expect(await refusal(host, "alethe_open_project", ["folder": "code/api"]).contains("absolute"))
    }

    @Test func callsWithoutATerminalAreRefused() async {
        await #expect(throws: OrchestratorToolError.self) {
            _ = try await control(FakeWorkspace([])).callTool(name: "alethe_terminals", arguments: [:], planner: nil)
        }
    }
}

@MainActor
@Suite struct WorkspacePromptTests {
    @Test func aPromptReachesAnIdleOrSuspendedAgent() async throws {
        let host = FakeWorkspace(workspace([.idle("a"), .idle("b").with { $0.state = .suspended }]))
        let idle = try await call(host, "alethe_prompt_terminal", ["terminalId": "a", "message": "hi"])
        #expect(idle["started"] == true)
        #expect(idle["resumed"] == false)
        let asleep = try await call(host, "alethe_prompt_terminal", ["terminalId": "b", "message": "wake"])
        #expect(asleep["resumed"] == true)
        #expect(host.sent == ["a: hi", "b: wake"].map { AgentNotice.signed($0, project: "Shop") })
    }

    @Test func aPromptThatDoesNotStartIsReported() async throws {
        let host = FakeWorkspace(workspace([.idle("a")]))
        host.startsWorkingOnPrompt = false
        let reply = try await call(host, "alethe_prompt_terminal", ["terminalId": "a", "message": "hi"])
        #expect(reply["started"] == false)
    }

    @Test func aPromptNeverAnswersForThePersonOrInterrupts() async {
        let host = FakeWorkspace(workspace([
            .idle("asking").with { $0.activity = .needsInput },
            .idle("busy").with { $0.activity = .working },
            .idle("starting").with { $0.activity = .starting },
            .idle("typing").with { $0.isInUse = true },
            .idle("draft").with { $0.isBeingTyped = true },
            .idle("shell").with { $0.isShell = true },
        ]))
        for id in ["me", "asking", "busy", "starting", "typing", "draft", "shell", "ghost"] {
            let answer = await refusal(host, "alethe_prompt_terminal", ["terminalId": .string(id), "message": "yes"])
            #expect(answer != "accepted", "\(id) was accepted")
        }
        #expect(host.sent.isEmpty)
    }

    @Test func anAgentWithoutAConversationMayBeAskingToTrustTheFolder() async throws {
        let host = FakeWorkspace(workspace([.idle("a")]))
        host.silent = ["a"]
        let answer = await refusal(host, "alethe_prompt_terminal", ["terminalId": "a", "message": "hi"])
        #expect(answer.contains("no conversation yet"))
        #expect(host.sent.isEmpty)
        let reply = try await call(host, "alethe_read_terminal", ["terminalId": "a"])
        #expect(reply["screen"] == "screen of a")
        #expect(reply["note"]?.stringValue?.contains("tell them") == true)
    }

    @Test func waitingEndsWhenTheTurnIsOver() async throws {
        let host = FakeWorkspace(workspace([.idle("a").with { $0.activity = .working }]))
        host.onRead = { host in
            if host.reads == 6 { host.change("a") { $0.activity = .done } }
        }
        let reply = try await call(host, "alethe_read_terminal", ["terminalId": "a", "wait": true, "timeoutMs": 5000])
        #expect(host.reads > 6)
        #expect(reply["note"] == "its turn is over")
        #expect(reply["messages"]?.arrayValue?.first?.objectValue?["text"] == "answer of a")
        #expect(reply["screen"] == nil)
    }

    @Test func waitingEndsAtOnceWhenThePersonIsAsked() async throws {
        let host = FakeWorkspace(workspace([.idle("a").with { $0.activity = .needsInput }]))
        let reply = try await call(host, "alethe_read_terminal", ["terminalId": "a", "wait": true])
        #expect(reply["screen"] == "screen of a")
        #expect(reply["note"]?.stringValue?.contains("tell them") == true)
    }

    @Test func waitingGivesUpAtTheTimeout() async throws {
        let host = FakeWorkspace(workspace([.idle("a").with { $0.activity = .working }]))
        let reply = try await call(host, "alethe_read_terminal", ["terminalId": "a", "wait": true, "timeoutMs": 50])
        #expect(reply["note"]?.stringValue?.contains("still working") == true)
    }
}
