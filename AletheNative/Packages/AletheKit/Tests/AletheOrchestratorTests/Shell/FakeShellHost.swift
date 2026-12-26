import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

actor FakeShellHost: ShellHost {
    private(set) var calls: [String] = []
    private var printed = ""
    private let refusesOpen: Bool
    private var exits: [String: @Sendable (Int32?) -> Void] = [:]
    private var running: Set<String> = []
    private var closed = false
    private(set) var holdsStops = false

    init(refusesOpen: Bool = false) {
        self.refusesOpen = refusesOpen
    }

    func open(_ id: String, run: UInt64, command: String, cwd: String,
              onExit: @escaping @Sendable (Int32?) -> Void) async throws(OrchestratorToolError) {
        if refusesOpen { throw OrchestratorToolError("the folder \(cwd) does not exist") }
        if closed { throw OrchestratorToolError("the orchestrator is shutting down") }
        calls.append("open \(id) run=\(run) \(command) @ \(cwd)")
        exits[id] = onExit
        running.insert(id)
    }

    func output(_ id: String, maxBytes: Int) -> String { printed }

    func stop(_ id: String) async throws(OrchestratorToolError) {
        calls.append("stop \(id)")
        running.remove(id)
        while holdsStops { try? await Task.sleep(for: .milliseconds(5)) }
    }

    func close() async {
        closed = true
        for id in running.sorted() { calls.append("stop \(id)") }
        running.removeAll()
        calls.append("close")
        while holdsStops { try? await Task.sleep(for: .milliseconds(5)) }
    }

    func holdStops(_ held: Bool) {
        holdsStops = held
    }

    func prints(_ text: String) {
        printed = text
    }

    func exit(_ id: String, code: Int32?) {
        exits[id]?(code)
    }
}

func shellCore(_ host: FakeShellHost = FakeShellHost(), store: OrchestratorJobStore? = nil) -> OrchestratorCore {
    OrchestratorCore(configuration: .init(store: store, shellHost: host))
}

func callShellTool(
    _ core: OrchestratorCore, _ name: String, _ arguments: OrderedJSON, planner: String? = nil
) async throws -> OrderedJSONObject {
    let body: OrderedJSON = [
        "jsonrpc": "2.0", "id": 10, "method": "tools/call",
        "params": ["name": .string(name), "arguments": arguments],
    ]
    let raw = try #require(await OrchestratorMCP.handle(body: body.compactRendered(), planner: planner, handler: core))
    let result = try #require(try OrderedJSON.parse(raw).objectValue?["result"]?.objectValue)
    let text = try #require(result["content"]?.arrayValue?.first?.objectValue?["text"]?.stringValue)
    if result["isError"] == true { return ["error": .string(text)] }
    return (try? OrderedJSON.parse(text).objectValue) ?? ["raw": .string(text)]
}

func openNpm(_ core: OrchestratorCore, planner: String? = nil) async throws -> OrderedJSONObject {
    try await callShellTool(core, "alethe_open_shell", ["command": "npm run dev", "cwd": "/app"], planner: planner)
}

func listedShell(_ core: OrchestratorCore, _ id: String) async -> Shell? {
    await core.snapshot().shells.first { $0.id == id }
}

func listedShell(_ core: OrchestratorCore, _ id: String, settlingAt status: ShellStatus) async -> Shell? {
    let deadline = ContinuousClock.now + .seconds(5)
    while ContinuousClock.now < deadline {
        if let found = await listedShell(core, id), found.status == status { return found }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return await listedShell(core, id)
}
