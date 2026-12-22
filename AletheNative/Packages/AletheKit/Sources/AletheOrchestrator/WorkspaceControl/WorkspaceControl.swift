import AletheIntegrations
import AletheModel
import Foundation

@MainActor
public struct WorkspaceControl {
    public struct Pace: Sendable {
        public var poll: Duration
        public var settle: Duration
        public var start: Duration

        public init(
            poll: Duration = .milliseconds(500),
            settle: Duration = .seconds(3),
            start: Duration = .seconds(15)
        ) {
            self.poll = poll
            self.settle = settle
            self.start = start
        }
    }

    typealias Call = @MainActor (WorkspaceControl, OrderedJSONObject, String) async throws -> OrderedJSON

    static let calls: [String: Call] = [
        "alethe_terminals": { try $0.list($1, caller: $2) },
        "alethe_computers": { control, _, _ in await control.listComputers() },
        "alethe_open_project": { control, arguments, _ in try control.openProject(arguments) },
        "alethe_open_grid": { control, arguments, _ in try control.openGrid(arguments) },
        "alethe_describe": { control, arguments, _ in try control.describe(arguments) },
        "alethe_list_folder": { control, arguments, _ in try control.folders.list(arguments.text("folder")) },
        "alethe_create_folder": { control, arguments, _ in try control.createFolder(arguments) },
        "alethe_read_file": { control, arguments, _ in try control.readFile(arguments) },
        "alethe_open_terminal": { try $0.openTerminal($1, caller: $2) },
        "alethe_prompt_terminal": { try await $0.prompt($1, caller: $2) },
        "alethe_read_terminal": { try await $0.read($1, caller: $2) },
        "alethe_wait": { try await $0.wait($1, caller: $2) },
        "alethe_report": { try $0.report($1, caller: $2) },
        "alethe_suspend_terminals": { try await $0.suspend($1, caller: $2) },
        "alethe_resume_terminal": { try $0.resume($1, caller: $2) },
    ]

    nonisolated public static let tools = OrchestratorMCP.toolList("workspace-tools")

    let host: any WorkspaceControlHost
    let computers: (any LinkedComputerCalls)?
    let followed: FollowedAgents
    let pace: Pace
    let clock = ContinuousClock()

    public init(
        host: any WorkspaceControlHost,
        computers: (any LinkedComputerCalls)? = nil,
        followed: FollowedAgents = FollowedAgents(),
        pace: Pace = Pace()
    ) {
        self.host = host
        self.computers = computers
        self.followed = followed
        self.pace = pace
    }

    func handles(_ name: String) -> Bool { Self.calls[name] != nil }

    func callTool(name: String, arguments: OrderedJSONObject, planner: String?) async throws -> OrderedJSON {
        guard let call = Self.calls[name] else { throw OrchestratorToolError("unknown tool \(name)") }
        guard let planner else { throw OrchestratorToolError("only an agent running in an Alethe terminal can use \(name)") }
        if name != Self.computersTool, let computer = arguments.text("computer"), !isThisComputer(computer) {
            return try await forward(name, arguments, to: computer, caller: planner)
        }
        return try await call(self, arguments, planner)
    }

    private func list(_ arguments: OrderedJSONObject, caller: String) throws -> OrderedJSON {
        let shown = try arguments.text("project").map { [try project($0)] } ?? projects
        return ["projects": .array(shown.map { $0.json(caller: caller) })]
    }

    private func openTerminal(_ arguments: OrderedJSONObject, caller: String) throws -> OrderedJSON {
        let project = try project(arguments.requiredText("project"))
        let agent = arguments.text("agent") ?? terminals.first { $0.id == caller }?.agent ?? WorkerAgent.claude
        guard host.agents.contains(agent) else {
            throw OrchestratorToolError("unknown agent \(agent): use one of \(host.agents.joined(separator: ", "))")
        }
        let model = arguments.text("model")
        if let model {
            guard [WorkerAgent.claude, WorkerAgent.codex].contains(agent), OrchestrationPreferences.isName(model) else {
                throw OrchestratorToolError("model must be one word, and only claude and codex take it")
            }
        }
        let grid = try arguments.text("grid").map { try grid($0, in: project).id }
        let message = arguments.text("message")
        let id = try host.openTerminal(OpenTerminalRequest(
            projectID: project.id, agent: agent, message: message.map { signed($0, by: caller) },
            title: arguments.text("title"), model: model, gridID: grid
        ))
        if message != nil { follow(id, for: caller, hasWorked: false) }
        return [
            "terminalId": .string(id),
            "projectId": .string(project.id),
            "next": .string(message == nil ? "send it a message with alethe_prompt_terminal" : Self.nextStep),
        ]
    }

    private func resume(_ arguments: OrderedJSONObject, caller: String) throws -> OrderedJSON {
        let target = try terminal(arguments.requiredText("terminalId"))
        guard !target.isRunning else { throw OrchestratorToolError("it is already running") }
        try host.resume(target.id)
        return try terminal(target.id).json(caller: caller)
    }

    var projects: [ControlledProject] {
        host.projects().map { project in
            var project = project
            for index in project.terminals.indices {
                project.terminals[index].report = followed.reports[project.terminals[index].id]
            }
            return project
        }
    }

    var terminals: [ControlledTerminal] { projects.flatMap(\.terminals) }

    func terminal(_ id: String) throws -> ControlledTerminal {
        guard let found = terminals.first(where: { $0.id == id }) else {
            throw OrchestratorToolError("unknown terminal \(id): call alethe_terminals for the current ids")
        }
        return found
    }

    func project(_ reference: String) throws -> ControlledProject {
        let projects = projects
        if let exact = projects.first(where: { $0.id == reference }) { return exact }
        let folder = URL(filePath: WorkspaceFolders.expanded(reference)).standardizedFileURL.path
        if let located = projects.first(where: { URL(filePath: $0.folder).standardizedFileURL.path == folder }) {
            return located
        }
        let named = projects.filter { $0.name.caseInsensitiveCompare(reference) == .orderedSame }
        guard let match = named.first else {
            throw OrchestratorToolError("unknown project \(reference): call alethe_terminals, or alethe_open_project with its folder")
        }
        guard named.count == 1 else {
            throw OrchestratorToolError("\(named.count) projects are called \(reference): pass the projectId")
        }
        return match
    }
}

extension OrderedJSONObject {
    func text(_ key: String) -> String? {
        let value = self[key]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
        return value?.isEmpty == false ? value : nil
    }

    func requiredText(_ key: String) throws -> String {
        guard let value = text(key) else { throw OrchestratorToolError("missing \(key)") }
        return value
    }
}
