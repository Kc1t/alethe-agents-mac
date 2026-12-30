import AletheIntegrations
import AletheModel
@testable import AletheOrchestrator
import Foundation
import Testing

private let windowsOnly: Set<String> = ["alethe_offer_chat"]
private let shellTools = ["alethe_open_shell", "alethe_shell_output"]
private let windowsShells = """

    Shells - plain terminals
    - For anything that should keep running where the person can see it (a dev server, a watcher,
      logs, a long build), open it with alethe_open_shell instead of running it hidden in your own
      shell. The person sees it on Alethe's board, can stop and restart it there, and it outlives
      you. Read what it printed with alethe_shell_output.
    - Keep the command in the foreground (docker compose up, not up -d): a detached command returns
      at once, and the person can no longer stop it from the board.
    - Pass the project's folder as cwd; without it the shell starts in your terminal's folder.

    """
private let macOnly = [
    "alethe_queue_add", "alethe_queue_list", "alethe_queue_cancel", "alethe_queue_run_now", "alethe_queue_reorder",
]
private let unknownMobile = #"error: unknown rule set "Mobile". Available: General, Backend, Frontend"#

private struct ProseHandler: OrchestratorToolHandler {
    func callTool(name: String, arguments: OrderedJSONObject, planner: String?) async throws -> OrderedJSON {
        .string("line one\nline \"two\"")
    }
}

private func fixture(_ name: String, _ ext: String) throws -> String {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fixtures/windows"))
    return try String(contentsOf: url, encoding: .utf8)
}

private func windowsTools() throws -> [OrderedJSONObject] {
    try OrderedJSON.parse(fixture("tools", "json")).arrayValue?.compactMap(\.objectValue) ?? []
}

private func windowsInstructions(_ when: String = PlannerInstructions.asks) throws -> String {
    let text = try fixture("planner-instructions", "txt").trimmingCharacters(in: .whitespacesAndNewlines)
    let workers = "\nWorkers - other agents\n"
    #expect(text.contains(workers))
    return text.replacingOccurrences(of: workers, with: when + workers)
}

private func replacing(_ text: String?, _ pairs: [(String, String)]) -> OrderedJSON {
    var result = text ?? ""
    for (old, new) in pairs {
        #expect(result.contains(old), "Windows no longer says: \(old)")
        result = result.replacingOccurrences(of: old, with: new)
    }
    return .string(result)
}

private func editingProperty(
    _ tool: OrderedJSONObject, _ edit: (inout OrderedJSONObject) -> Void
) -> OrderedJSONObject {
    var tool = tool
    var schema = tool["inputSchema"]?.objectValue ?? [:]
    var properties = schema["properties"]?.objectValue ?? [:]
    edit(&properties)
    schema["properties"] = .object(properties)
    tool["inputSchema"] = .object(schema)
    return tool
}

private func macDelegate(_ windows: OrderedJSONObject, queue: OrderedJSON?) -> OrderedJSONObject {
    editingProperty(windows) { properties in
        var role = properties["role"]?.objectValue ?? [:]
        role["description"] = replacing(role["description"]?.stringValue, [
            (" alethe_status lists the roles and what each one runs on; a row", " A row"),
        ])
        properties["role"] = .object(role)
        properties["queue"] = queue
    }
}

private func rpc(
    _ method: String, _ params: OrderedJSON, handler: some OrchestratorToolHandler, tools: OrderedJSON? = nil
) async throws -> OrderedJSONObject {
    let body: OrderedJSON = ["jsonrpc": "2.0", "id": 5, "method": .string(method), "params": params]
    let raw = try #require(await OrchestratorMCP.handle(
        body: body.compactRendered(), planner: "pty-1", handler: handler, tools: tools ?? OrchestratorMCP.tools
    ))
    return try #require(try OrderedJSON.parse(raw).objectValue?["result"]?.objectValue)
}

private func instructions(_ handler: some OrchestratorToolHandler) async throws -> String? {
    try await rpc("initialize", ["protocolVersion": "2025-06-18"], handler: handler)["instructions"]?.stringValue
}

private func call(
    _ handler: some OrchestratorToolHandler, _ name: String, _ arguments: OrderedJSON = [:]
) async throws -> (text: String, isError: Bool) {
    let result = try await rpc("tools/call", ["name": .string(name), "arguments": arguments], handler: handler)
    let text = try #require(result["content"]?.arrayValue?.first?.objectValue?["text"]?.stringValue)
    return (text, result["isError"] == true)
}

private func launchers(_ kinds: [String]) -> WorkerLaunchers {
    var configured = WorkerLaunchers()
    for kind in kinds { configured.set(Launcher(kind: kind, program: URL(filePath: "/bin/sh"), arguments: [])) }
    return configured
}

@Suite struct PlannerGuideTests {
    @Test func theToolListIsWindowsApartFromWhatTheMacCannotRun() throws {
        let windows = try windowsTools()
        let mac = OrchestratorMCP.listedTools(shells: true).arrayValue?.compactMap(\.objectValue) ?? []
        let shared = windows.filter { !windowsOnly.contains($0["name"]?.stringValue ?? "") }
        let sharedNames = shared.compactMap { $0["name"]?.stringValue }.filter { !shellTools.contains($0) }
        #expect(mac.compactMap { $0["name"]?.stringValue } == sharedNames + macOnly + shellTools)
        let bare = OrchestratorMCP.tools.arrayValue?.compactMap { $0.objectValue?["name"]?.stringValue }
        #expect(bare == sharedNames + macOnly, "without a shell host the shell tools are left out")
        let delegate = mac.first(where: { $0["name"] == "alethe_delegate" })
        let queue = delegate?["inputSchema"]?.objectValue?["properties"]?.objectValue?["queue"]
        #expect(queue != nil, "the Mac keeps its own queue option on alethe_delegate")
        for tool in shared {
            let name = tool["name"]?.stringValue ?? ""
            let expected = name == "alethe_delegate" ? macDelegate(tool, queue: queue) : tool
            #expect(mac.first(where: { $0["name"] == tool["name"] }) == expected, "\(name) differs from Windows")
        }
    }

    @Test func theRouterListsTheShellToolsOnlyWhereSomethingCanRunThem() async throws {
        let names = { (router: PlannerToolRouter) in
            router.tools.arrayValue?.compactMap { $0.objectValue?["name"]?.stringValue } ?? []
        }
        let bare = PlannerToolRouter(core: OrchestratorCore(), workspace: nil)
        #expect(!names(bare).contains("alethe_open_shell"))
        let core = OrchestratorCore(configuration: .init(shellHost: FakeShellHost()))
        let hosted = PlannerToolRouter(core: core, workspace: nil, shells: await core.hasShellHost)
        #expect(names(hosted).suffix(2) == ["alethe_open_shell", "alethe_shell_output"])
        #expect(await !OrchestratorCore().hasShellHost)
    }

    @Test func withAShellHostTheHandshakeAddsTheShellsSectionInWindowsWords() async throws {
        let workers = launchers(["codex", "claude"])
        let core = OrchestratorCore(configuration: .init(launchers: workers, concurrencyLimit: 3,
                                                         shellHost: FakeShellHost()))
        await core.applyWorkerRules(nil)
        let windows = try windowsInstructions()
        let line = "Up to 3 run at once; the rest wait in line.\n"
        #expect(windows.contains(line))
        let expected = windows
            .replacingOccurrences(of: "Alethe can run other agents as workers for you.",
                                  with: "Alethe can run work for you in two ways.")
            .replacingOccurrences(of: line, with: line + windowsShells)
        #expect(try await instructions(core) == expected)
    }

    @Test func answeringOffersCancelAndSaysCancelEndsTheTurn() throws {
        let tools = OrchestratorMCP.tools.arrayValue?.compactMap(\.objectValue) ?? []
        let answer = try #require(tools.first { $0["name"] == "alethe_answer" })
        let decision = answer["inputSchema"]?.objectValue?["properties"]?.objectValue?["decision"]?.objectValue
        #expect(decision?["enum"] == ["accept", "acceptForSession", "decline", "cancel"])
        #expect(answer["description"]?.stringValue?.contains("cancel ends its turn") == true)
        #expect(CodexApprovalDecision(named: "cancel") == .abort)
    }

    @Test func theHandshakeTellsThePlannerItIsInAletheWithTheLiveState() async throws {
        let workers = launchers(["codex", "claude"])
        let core = OrchestratorCore(configuration: .init(launchers: workers, concurrencyLimit: 3))
        await core.applyWorkerRules(nil)
        let expected = try windowsInstructions()
        #expect(try await instructions(core) == expected)
    }

    @Test func aSessionOpenedToOrchestrateIsNotAskedAgain() async throws {
        let workers = launchers(["codex", "claude"])
        let core = OrchestratorCore(configuration: .init(launchers: workers, concurrencyLimit: 3))
        await core.applyWorkerRules(nil)
        await core.registerPlanner(Planner(id: "pty-1", label: "lead", agent: "claude", orchestrate: true))
        #expect(await core.choseToOrchestrate("pty-1"))
        #expect(try await instructions(core) == windowsInstructions(PlannerInstructions.wasChosen))
        await core.registerPlanner(Planner(id: "pty-1", label: "lead", agent: "claude"))
        #expect(await !core.choseToOrchestrate("pty-1"))
        #expect(await !core.choseToOrchestrate(nil))
        #expect(try await instructions(core) == windowsInstructions())
    }

    @Test func onlyAnAskingPlannerIsToldToAskOnTheDelegateTool() throws {
        let description = { (router: PlannerToolRouter) in
            router.tools(for: "pty-1").arrayValue?.compactMap(\.objectValue)
                .first { $0["name"] == "alethe_delegate" }?["description"]?.stringValue
        }
        let plain = try #require(description(PlannerToolRouter(core: OrchestratorCore(), workspace: nil)))
        let asking = description(PlannerToolRouter(core: OrchestratorCore(), workspace: nil, asks: true))
        #expect(asking == plain + PlannerInstructions.asksOnDelegate)
    }

    @Test func theChoiceSurvivesTheSavedPlanner() {
        let chosen = Planner(id: "a", label: "a", agent: "claude", orchestrate: true)
        #expect(Planner(json: chosen.json) == chosen)
        let undecided = Planner(id: "a", label: "a", agent: "claude")
        #expect(undecided.json.objectValue?["orchestrate"] == nil)
        #expect(Planner(json: undecided.json) == undecided)
    }

    @Test func withNoWorkerAndOnlyTheGeneralSetItSaysSoAndAsksForNoChoice() async throws {
        let core = OrchestratorCore()
        await core.applyWorkerRules([WorkerRuleSet(id: "general", name: "General", text: "Be careful.")])
        let text = try #require(try await instructions(core))
        #expect(text.contains("""
            - No worker is configured yet, so alethe_delegate will fail until one is. Tell the person
              to set one up in Alethe.\n
            """))
        #expect(text.contains("\nRule sets: General (always applied)\n- Read a set with alethe_rules before"))
        #expect(!text.contains("When you delegate, name the set"))
        for tool in windowsOnly { #expect(!text.contains(tool), "the Mac does not offer \(tool)") }
        for tool in shellTools { #expect(!text.contains(tool), "no shell host, so no \(tool)") }

        await core.applyWorkerRules([])
        #expect(try await instructions(core)?.contains("Rule sets") == false)
    }

    @Test func theAppsRouterPassesTheInstructionsOn() async throws {
        let router = PlannerToolRouter(core: OrchestratorCore(), workspace: nil)
        let result = try await rpc("initialize", [:], handler: router, tools: router.tools)
        #expect(result["instructions"]?.stringValue?.hasPrefix("You are running inside Alethe") == true)
    }

    @Test func theGuideIsWindowsTextAsPlainProse() async throws {
        let guide = try await call(OrchestratorCore(), "alethe_guide")
        let expected = try fixture("planner-guide", "md")
        #expect(!guide.isError)
        #expect(guide.text == expected)
    }

    @Test func aToolThatAnswersWithTextReachesThePlannerAsThatText() async throws {
        let answered = try await call(ProseHandler(), "alethe_status")
        #expect(answered.text == "line one\nline \"two\"")
    }

    @Test func theRulesToolListsTheSetsAndReadsOneByName() async throws {
        let core = OrchestratorCore()
        await core.applyWorkerRules(nil)
        #expect(try await call(core, "alethe_rules").text == #"{"sets":["General","Backend","Frontend"]}"#)
        let backend = try await call(core, "alethe_rules", ["name": "  backend "])
        #expect(backend.text == WorkerRuleSet.defaults.first { $0.id == "backend" }?.text)
        let unknown = try await call(core, "alethe_rules", ["name": "Mobile"])
        #expect(unknown.isError)
        #expect(unknown.text == unknownMobile)

        await core.applyWorkerRules([])
        #expect(try await call(core, "alethe_rules").text == #"{"sets":[]}"#)
        #expect(try await call(core, "alethe_rules", ["name": "Mobile"]).text
            == #"error: unknown rule set "Mobile". Available: none"#)
    }

    @Test func delegatingWithAnUnknownSetIsRefusedInTheSameWords() async throws {
        let core = OrchestratorCore()
        await core.applyWorkerRules(nil)
        let refused = try await call(core, "alethe_delegate", ["tasks": ["x"], "cwd": "/tmp", "rules": "Mobile"])
        #expect(refused.isError)
        #expect(refused.text == unknownMobile)
    }

    @Test func readOnlyAndAskingForApprovalAreRefusedTogether() async throws {
        let core = OrchestratorCore()
        let refused = try await call(core, "alethe_delegate", [
            "tasks": ["x"], "cwd": "/tmp", "readOnly": true, "askForApproval": true,
        ])
        #expect(refused.isError)
        #expect(refused.text == "error: readOnly and askForApproval cannot be combined")
        #expect(await core.snapshot().jobs.isEmpty)
    }

    @Test func aBadDecisionListsCancelAndTheAnswerEchoesWhatWasSent() async throws {
        let core = OrchestratorCore()
        let refused = try await call(core, "alethe_answer", ["jobId": "job-01", "decision": "yes"])
        #expect(refused.text == "error: decision must be one of accept, acceptForSession, decline, cancel")
        let echoed = OrchestratorCore.echoing(["answered": "job-01", "decision": "abort"], "cancel")
        #expect(echoed == ["answered": "job-01", "decision": "cancel"])
    }
}
