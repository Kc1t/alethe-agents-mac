import AletheAgents
import AletheFoundation
import AletheIntegrations
import AletheModel
import AletheOrchestrator
import AletheTerminal
import Foundation
import Observation

@Observable
@MainActor
final class OrchestratorService {
    private(set) var snapshot = OrchestratorSnapshot()
    private(set) var isPrepared = false
    private(set) var hasSnapshot = false
    private var workerRules: [WorkerRuleSet]? = []
    private var settings = OrchestrationPreferences()
    @ObservationIgnored var workspaceHost: (any WorkspaceControlHost)?
    @ObservationIgnored var linkedComputers: @MainActor () -> (any LinkedComputerCalls)? = { nil }

    @ObservationIgnored let followed = FollowedAgents()
    @ObservationIgnored let workerPanes = WorkerPaneFollower()
    @ObservationIgnored var following: Task<Void, Never>?
    @ObservationIgnored nonisolated private let waiting = WaitingCalls()

    @ObservationIgnored private var setup: Setup?
    @ObservationIgnored private var isEnabled: @MainActor () -> Bool = { false }
    @ObservationIgnored private var leftovers: Task<Void, Never>?
    @ObservationIgnored var preparing: Task<OrchestratorCore?, Never>?
    @ObservationIgnored private var observation: Task<Void, Never>?
    @ObservationIgnored private var isShutDown = false
    @ObservationIgnored var shellsWanted = false
    @ObservationIgnored var shellSetup: OrchestratorShellSetup?
    @ObservationIgnored var playbooksWatch: Task<Void, Never>?

    private struct Setup {
        var profileDirectory: URL
        var registry: WorkerRegistry
        var launchers: LauncherCache
        var overrides: @MainActor () -> [String: String]
        var codexModels = CodexModelCatalog()
    }

    func start(profileDirectory: URL, launchers: LauncherCache,
               overrides: @escaping @MainActor () -> [String: String],
               isEnabled: @escaping @MainActor () -> Bool) {
        guard setup == nil else { return }
        let registry = WorkerRegistry(profileDirectory: profileDirectory)
        setup = Setup(profileDirectory: profileDirectory, registry: registry, launchers: launchers, overrides: overrides)
        self.isEnabled = isEnabled
        leftovers = Task.detached(priority: .utility) {
            guard FileManager.default.fileExists(atPath: registry.url.path) else { return }
            _ = await registry.terminateLeftovers()
        }
    }

    func prepared() async -> OrchestratorCore? {
        if let preparing { return await preparing.value }
        guard let setup, !isShutDown else { return nil }
        let overrides = setup.overrides()
        let leftovers = leftovers
        let (cache, registry, profileDirectory) = (setup.launchers, setup.registry, setup.profileDirectory)
        let (shell, shellEnvironment) = (ShellLaunch.userShell, ShellLaunch.environment())
        let task = Task { [weak self] () -> OrchestratorCore? in
            let (core, shells) = await Task.detached(priority: .userInitiated) {
                () -> (OrchestratorCore, OrchestratorShellSetup) in
                await leftovers?.value
                let launchers = WorkerLaunchers.resolve { cache.resolve($0, override: overrides[$0]) }
                let directories = cache.searchDirectories
                let core = OrchestratorCore(configuration: OrchestratorCore.Configuration(
                    launchers: launchers,
                    store: OrchestratorJobStore(profileDirectory: profileDirectory),
                    registry: registry,
                    environment: { WorkerEnvironment.make(for: $0, searchDirectories: directories) }
                ))
                await core.restore()
                let environment = OrchestratorShells.environment(shellEnvironment, searchDirectories: directories)
                return (core, OrchestratorShellSetup(shell: shell, environment: environment, registry: registry))
            }.value
            if let self {
                self.shellSetup = shells
                await core.applySettings(self.settings)
                await core.applyWorkerRules(self.workerRules)
                await self.syncShells(core)
                self.watchPlaybooks(core)
            }
            self?.observe(core)
            return core
        }
        preparing = task
        return await task.value
    }

    private func observe(_ core: OrchestratorCore) {
        isPrepared = true
        guard !isShutDown else { return }
        observation = Task { [weak self] in
            for await snapshot in await core.snapshots() {
                guard let self else { return }
                self.snapshot = snapshot
                if !self.hasSnapshot { self.hasSnapshot = true }
            }
        }
    }

    func registerPlanner(_ planner: Planner) {
        Task { await prepared()?.registerPlanner(planner) }
    }

    nonisolated func handleMcp(body: Data, planner: String?) async -> AgentHookServer.McpReply {
        guard let core = await coreIfEnabled() else { return .unavailable }
        let shells = await core.hasShellHost
        let asks = await !core.choseToOrchestrate(planner)
        let router = PlannerToolRouter(core: core, workspace: await workspaceControl(), shells: shells, asks: asks)
        let reply = await waiting.answer(body, planner: planner) {
            await OrchestratorMCP.handle(body: body, planner: planner, handler: router,
                                         tools: router.tools(for: planner))
        }
        await followAgents()
        return reply.map { .body($0) } ?? .accepted
    }

    var linkedComputerControl: WorkspaceControl? {
        workspaceHost.map { WorkspaceControl(host: $0, followed: followed) }
    }

    func workspaceControl() -> WorkspaceControl? {
        guard settings.workspaceControl == true else { return nil }
        return workspaceHost.map { WorkspaceControl(host: $0, computers: linkedComputers(), followed: followed) }
    }

    private func coreIfEnabled() async -> OrchestratorCore? {
        guard isEnabled() else { return nil }
        return await prepared()
    }

    func answer(job: String, decision: String) async throws -> OrderedJSON {
        try await callTool("alethe_answer", ["jobId": .string(job), "decision": .string(decision)])
    }

    func diff(job: String) async -> String? {
        guard let core = await prepared(), let found = await core.job(job) else { return nil }
        return found.diff ?? ""
    }

    func message(job: String, text: String, steer: Bool) async throws -> OrderedJSON {
        try await callTool(steer ? "alethe_steer" : "alethe_send", ["jobId": .string(job), "message": .string(text)])
    }

    func applyWorkerRules(_ value: [WorkerRuleSet]?) async {
        workerRules = value
        if let preparing, let core = await preparing.value { await core.applyWorkerRules(value) }
    }

    func applySettings(_ value: OrchestrationPreferences) async {
        settings = value.normalized
        if let preparing, let core = await preparing.value { await core.applySettings(settings) }
    }

    func codexModels() async throws(CodexModelListError) -> [CodexModelOption] {
        guard let setup else { throw CodexModelListError.notInstalled }
        let (cache, override) = (setup.launchers, setup.overrides()["codex"])
        return try await setup.codexModels.models { () async throws(CodexModelListError) -> [CodexModelOption] in
            guard let path = cache.resolve("codex", override: override) else { throw CodexModelListError.notInstalled }
            let launcher = Launcher.codexAppServer(program: URL(filePath: path))
            let environment = WorkerEnvironment.make(for: launcher, searchDirectories: cache.searchDirectories)
            return try await CodexModelList.ask(launcher, environment: environment,
                                                directory: FileManager.default.homeDirectoryForCurrentUser)
        }
    }

    func setConcurrencyLimit(_ limit: Int) async {
        await prepared()?.setConcurrencyLimit(limit)
    }

    private func callTool(_ name: String, _ arguments: OrderedJSONObject) async throws -> OrderedJSON {
        guard let core = await prepared() else { throw OrchestratorToolError("the orchestrator is not running") }
        return try await core.callTool(name: name, arguments: arguments, planner: nil)
    }

    func shutdown() async {
        isShutDown = true
        following?.cancel()
        playbooksWatch?.cancel()
        if let preparing, let core = await preparing.value {
            await core.shutdown()
        }
        observation?.cancel()
        observation = nil
        await leftovers?.value
    }
}
