import AletheAgents
import AletheIntegrations
import AletheModel
import AletheOrchestrator
import AletheTerminal
import Foundation

@MainActor
final class AppWorkspaceControl: WorkspaceControlHost {
    private static let deliveryDeadlineSeconds = 130
    private static let bootSeconds = 10
    private static let quietAfterTurnSeconds = 4
    private static let conversationRoles: Set<Handoff.Event.Role> = [.user, .assistant, .question]
    nonisolated private static let transcriptLimit = 2_000

    private(set) weak var environment: AppEnvironment?
    var typing: Set<TabID> = []
    var questions = OpenQuestions()
    private let stage = TerminalStage()
    private var launchedWithPrompt: Set<TabID> = []

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    var agents: [String] {
        AgentRegistry.builtin.enabledKinds(environment?.preferences?.document.enabledAgents).map(\.rawValue)
    }

    func projects() -> [ControlledProject] {
        guard let environment, let document = environment.workspace?.document else { return [] }
        let mounted = document.mountedTabIDs
        return document.projects.map { project in
            let panes = project.panes.filter { $0.content.isTerminal && !project.isArchived($0) }
            let terminals = panes.flatMap { pane in
                pane.tabs.map { tab in
                    var terminal = describe(tab, mounted: mounted, environment: environment)
                    terminal.gridID = pane.gridID?.rawValue
                    return terminal
                }
            }
            var result = ControlledProject(id: project.id.rawValue, name: project.name, folder: project.folder,
                                           terminals: terminals)
            result.description = Self.description(project.description, project.describedAt)
            result.grids = project.openGrids.map { grid in
                ControlledGrid(id: grid.id.rawValue, name: grid.name,
                               description: Self.description(grid.description, grid.describedAt))
            }
            return result
        }
    }

    func openProject(folder: String, name: String?) throws -> String {
        let environment = try running()
        let path = URL(filePath: folder).standardizedFileURL.path
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw OrchestratorToolError("there is no folder at \(path)")
        }
        let projects = environment.workspace?.document.projects ?? []
        if let known = projects.first(where: { URL(filePath: $0.folder).standardizedFileURL.path == path }) {
            return known.id.rawValue
        }
        var added: ProjectID?
        environment.workspace?.update { document in
            added = document.addProject(name: name ?? URL(filePath: path).lastPathComponent, folder: path,
                                        color: .next(after: document.projects.count))
        }
        guard let added else { throw OrchestratorToolError("Alethe has no workspace open") }
        environment.notifier.post(title: String(localized: "workspaceControl.notify.project"), body: path)
        return added.rawValue
    }

    func openGrid(_ name: String, in project: String) throws -> String {
        let environment = try running()
        let id = ProjectID(rawValue: project)
        if let problem = environment.workspace?.document.gridNameProblem(name, in: id) {
            let isTaken = problem == .taken
            throw OrchestratorToolError(
                isTaken ? "an archived grid already has that name" : "a grid cannot have that name"
            )
        }
        var added: ProjectGridID?
        environment.workspace?.update { added = $0.addBackgroundGrid(named: name, in: id) }
        guard let added else { throw OrchestratorToolError("the grid could not be created") }
        return added.rawValue
    }

    func describe(_ text: String, project: String, grid: String?) throws {
        try running().workspace?.update {
            $0.describe(ProjectID(rawValue: project), grid: grid.map(ProjectGridID.init(rawValue:)), as: text)
        }
    }

    func openTerminal(_ request: OpenTerminalRequest) throws -> String {
        let environment = try running()
        let kind = AgentKind(rawValue: request.agent)
        guard kind != .shell || request.message == nil else {
            throw OrchestratorToolError("a shell takes no message: run commands in your own terminal")
        }
        let startsUnrestricted = AgentRegistry.builtin.descriptor(for: kind)?.unrestrictedFlag != nil
            && environment.preferences?.document.alwaysStartUnrestricted == true
        let folder = environment.workspace?.document.projects.first { $0.id.rawValue == request.projectID }?.folder
        let isReviewed = kind == .codex && !startsUnrestricted
            && folder.flatMap { environment.trustedFolder(for: $0, agent: kind) } != nil
        let model = request.model.map { ["--model", $0] } ?? []
        let tab = PaneTab(agent: request.agent, title: request.title, unrestricted: startsUnrestricted,
                          extraArguments: model + (isReviewed ? CodexLaunchPolicy.reviewedAutomatically : []))
        environment.workspace?.update {
            $0.addBackgroundPane(to: ProjectID(rawValue: request.projectID), tab: tab,
                                 grid: request.gridID.map(ProjectGridID.init(rawValue:)))
        }
        try start(tab.id, prompt: request.message)
        announce("workspaceControl.notify.opened", tab.id)
        return tab.id.rawValue
    }

    func send(_ message: String, to terminal: String) async throws {
        let environment = try running()
        let id = TabID(rawValue: terminal)
        if environment.terminals.states[id] == .running {
            guard await type(message, into: id) else {
                throw OrchestratorToolError("the message could not be typed into that terminal")
            }
        } else {
            try start(id, prompt: message)
        }
        announce("workspaceControl.notify.prompted", id)
    }

    func wake(_ terminal: String, with notice: String) async -> Bool {
        await type(notice, into: TabID(rawValue: terminal))
    }

    func resume(_ terminal: String) throws {
        try start(TabID(rawValue: terminal))
        announce("workspaceControl.notify.resumed", TabID(rawValue: terminal))
    }

    func canResume(_ terminal: String) async -> Bool {
        guard let found = try? locate(TabID(rawValue: terminal)), let session = found.tab.sessionID
        else { return false }
        let kind = AgentKind(rawValue: found.tab.agent), folder = found.folder
        return await Task.detached { SessionResume.isResumable(kind, sessionID: session, cwd: folder) }.value
    }

    func suspend(_ terminals: [String]) {
        guard let environment, !terminals.isEmpty else { return }
        let ids = terminals.map(TabID.init(rawValue:))
        let names = ids.compactMap { try? locate($0).tab }.map(environment.terminals.displayName(of:))
        for id in ids {
            let view = environment.terminals.view(for: id)
            environment.terminals.hibernate(id)
            stage.dismiss(view)
        }
        environment.notifier.post(title: String(localized: "workspaceControl.notify.suspended"),
                                  body: names.joined(separator: ", "))
    }

    func messages(of terminal: String, limit: Int) async -> [ControlledMessage] {
        guard let found = try? locate(TabID(rawValue: terminal)), let session = found.tab.sessionID else { return [] }
        let kind = AgentKind(rawValue: found.tab.agent), folder = found.folder
        let events = await Task.detached(priority: .userInitiated) {
            Handoff.transcriptSnapshot(agent: kind, folder: folder, session: session, since: nil,
                                       limit: Self.transcriptLimit)
        }.value
        guard events.sessionID == session else { return [] }
        return events.messages.filter { Self.conversationRoles.contains($0.role) }.suffix(limit)
            .map { ControlledMessage(role: $0.role.rawValue, text: $0.text) }
    }

    func screen(of terminal: String) -> String? {
        environment?.terminals.view(for: TabID(rawValue: terminal))?.viewportText()?
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension AppWorkspaceControl {
    private func running() throws -> AppEnvironment {
        guard let environment, environment.workspace != nil else {
            throw OrchestratorToolError("Alethe has no workspace open")
        }
        return environment
    }

    func locate(_ id: TabID) throws -> (tab: PaneTab, folder: String) {
        guard let (project, pane) = environment?.workspace?.document.paneHolding(id),
              let tab = pane.tabs.first(where: { $0.id == id }) else {
            throw OrchestratorToolError("unknown terminal \(id.rawValue)")
        }
        return (tab, tab.workingDirectory ?? project.folder)
    }

    private func start(_ id: TabID, prompt: String? = nil) throws {
        let environment = try running()
        guard let (project, pane) = environment.workspace?.document.paneHolding(id) else {
            throw OrchestratorToolError("unknown terminal \(id.rawValue)")
        }
        guard !pane.isDisabled else { throw OrchestratorToolError("the person turned that terminal off") }
        if prompt != nil, environment.terminals.isWaitingToStart(id),
           launchedWithPrompt.contains(id) || pane.tabs.first(where: { $0.id == id })?.initialPrompt != nil {
            throw OrchestratorToolError("that terminal is still starting; send the message once it is running")
        }
        let tab = try prepare(id, prompt: prompt, environment: environment)
        if environment.terminals.states[id] == nil { environment.terminals.suspend(id) }
        if environment.terminals.states[id] == nil {
            environment.terminals.ensureStarted(tab, in: project, environment: environment)
        } else {
            environment.terminals.restart(tab, in: project, environment: environment)
        }
        if case .notFound(let command) = environment.terminals.states[id] {
            throw OrchestratorToolError("\(command) was not found on this computer")
        }
        if case .failed(let message) = environment.terminals.states[id] {
            throw OrchestratorToolError("it did not start: \(message)")
        }
        stage.present(id, from: environment.terminals)
    }

    private func prepare(_ id: TabID, prompt: String?, environment: AppEnvironment) throws -> PaneTab {
        var tab = try locate(id).tab
        launchedWithPrompt.remove(id)
        guard let prompt else { return tab }
        guard AgentLaunchPrompt.isSupported(by: AgentKind(rawValue: tab.agent)) else {
            environment.workspace?.update { $0.updateTab(id) { $0.initialPrompt = prompt } }
            return try locate(id).tab
        }
        tab.extraArguments += AgentLaunchPrompt.arguments(prompt)
        launchedWithPrompt.insert(id)
        return tab
    }

    private func announce(_ title: String.LocalizationValue, _ id: TabID) {
        guard let environment, let (project, _) = environment.workspace?.document.paneHolding(id),
              let tab = try? locate(id).tab else { return }
        environment.notifier.post(title: String(localized: title),
                                  body: "\(project.name) · \(environment.terminals.displayName(of: tab))",
                                  agent: tab.agent, tab: id)
    }

    private func describe(_ tab: PaneTab, mounted: Set<TabID>, environment: AppEnvironment) -> ControlledTerminal {
        let terminals = environment.terminals
        var result = ControlledTerminal(id: tab.id.rawValue, title: terminals.displayName(of: tab), agent: tab.agent,
                                        state: state(of: tab.id, in: terminals))
        result.isShell = AgentKind(rawValue: tab.agent) == .shell
        result.isVisible = mounted.contains(tab.id)
        result.isInUse = terminals.isInFront(tab.id)
        result.isBeingTyped = terminals.isBeingTyped(tab.id)
        result.activity = terminals.isWaitingToStart(tab.id) ? .starting : nil
        guard result.isRunning, let view = terminals.view(for: tab.id) else { return result }
        let age = Int(Date().timeIntervalSince(view.startedAt))
        let usage = environment.resources.terminals.first { $0.tab == tab.id }
        let quiet = Int(view.quietFor.components.seconds)
        let isStarting = isStarting(tab, activity: terminals.activity[tab.id], age: age, quiet: quiet)
        result.activity = isStarting ? .starting : terminals.activity[tab.id].flatMap(Self.activity)
        if isAsking(tab, on: view) { result.activity = .needsInput }
        result.quietSeconds = quiet
        result.hasPendingMessage = launchedWithPrompt.contains(tab.id) && terminals.activity[tab.id] == .idle
        result.ageSeconds = age
        result.memoryMB = usage.map { Int($0.memoryMB) }
        result.liveWorkers = environment.orchestrator.snapshot.jobs
            .count { $0.plannerID == tab.id.rawValue && !$0.status.settled }
        result.runsBackgroundCommand = BackgroundCommand.isRunning(in: usage?.children.lazy.map(Self.command) ?? [])
        return result
    }

    private static let shells: Set<String> = ["zsh", "bash", "sh", "fish"]

    private static func command(of node: ProcessNode) -> String {
        guard node.command.isEmpty, shells.contains(String(node.name.drop { $0 == "-" })) else { return node.command }
        return ProcessInspector.command(of: node.pid)
    }

    private static func description(_ text: String?, _ date: Date?) -> ControlledDescription? {
        text.map { ControlledDescription(text: $0, writtenAt: date) }
    }

    private func isStarting(_ tab: PaneTab, activity: AgentActivity?, age: Int, quiet: Int) -> Bool {
        if launchedWithPrompt.contains(tab.id), activity == .idle {
            return age < Self.bootSeconds || quiet < Self.quietAfterTurnSeconds
        }
        let isAgent = AgentKind(rawValue: tab.agent) != .shell
        return isAgent && tab.initialPrompt != nil && age < Self.deliveryDeadlineSeconds
    }

    private static func activity(_ activity: AgentActivity) -> ControlledTerminal.Activity? {
        let known: [AgentActivity: ControlledTerminal.Activity] = [
            .idle: .idle, .working: .working, .needsInput: .needsInput, .done: .done,
        ]
        return known[activity]
    }
}
