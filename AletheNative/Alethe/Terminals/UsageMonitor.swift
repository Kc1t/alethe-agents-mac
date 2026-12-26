import AletheAgents
import AletheFoundation
import AletheModel
import Foundation
import Observation

@Observable
@MainActor
final class UsageMonitor {
    static let providers: [AgentKind] = [.claude, .codex, .antigravity]
    static let webProviders: [AgentKind] = providers + [.kimi, .opencode]

    private(set) var usage: [AgentKind: ProviderUsage] = [:]
    private(set) var refreshing: Set<AgentKind> = []
    private(set) var authenticated: Set<AgentKind> = []
    private(set) var stale: Set<AgentKind> = []
    private(set) var staleReason: [AgentKind: String] = [:]
    var openRouter: OpenRouterUsage?
    var refreshingOpenRouter = false
    @ObservationIgnored var lastOpenRouterRefresh: Date?
    let secrets: any SecretStore = KeychainStore.forLaunch()
    @ObservationIgnored private var lastRefresh: [AgentKind: Date] = [:]
    @ObservationIgnored private(set) weak var environment: AppEnvironment?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private(set) lazy var reader = UsageReader { [weak self] in await self?.allows($0) ?? false }

    func start(environment: AppEnvironment) {
        self.environment = environment
        environment.preferences?.update { $0.keepUsageReadingFromBeforeConsent() }
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                if let self {
                    let providers = self.allowedProviders
                    let detected = await self.reader.signedIn(among: providers)
                    let newlySignedIn = detected.subtracting(self.authenticated)
                    self.authenticated = detected
                    for provider in Self.webProviders where !detected.contains(provider) {
                        self.usage[provider] = nil
                        self.stale.remove(provider)
                        self.staleReason[provider] = nil
                        self.lastRefresh[provider] = nil
                    }
                    await self.refresh(providers.filter {
                        detected.contains($0) && (newlySignedIn.contains($0) || self.isDue($0))
                    })
                    if self.openRouterIsDue { await self.refreshOpenRouter() }
                }
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }

    private static let interval: TimeInterval = 300
    private static let staleInterval: TimeInterval = 60

    private func isDue(_ provider: AgentKind) -> Bool {
        let interval = stale.contains(provider) ? Self.staleInterval : Self.interval
        return Date().timeIntervalSince(lastRefresh[provider] ?? .distantPast) >= interval
    }

    var shownProviders: [AgentKind] {
        let shown = Set(environment?.preferences?.document.usagePillProviders ?? [])
        return Self.providers.filter { shown.contains($0.rawValue) }
    }

    var allowedProviders: [AgentKind] { Self.webProviders.filter(allows) }

    func allows(_ provider: AgentKind) -> Bool {
        guard Self.providers.contains(provider) || environment?.interfaceStyle == .web else { return false }
        return environment?.preferences?.document.allowsUsageReading(of: provider.rawValue) == true
    }

    func turnOn(_ provider: AgentKind) async {
        environment?.preferences?.update { $0.allowUsageReading(of: provider.rawValue) }
        if provider == .openrouter { await refreshOpenRouter() } else { await refresh([provider]) }
    }

    func turnOff(_ provider: AgentKind) {
        environment?.preferences?.update { $0.stopUsageReading(of: provider.rawValue) }
        usage[provider] = nil
        if provider == .openrouter { openRouter = nil }
        authenticated.remove(provider)
        AIUsage.reconnectCredentials()
    }

    func refresh(_ providers: [AgentKind] = UsageMonitor.webProviders) async {
        guard let environment else { return }
        var jobs: [(AgentKind, String?)] = []
        for provider in providers where allows(provider) && !refreshing.contains(provider) && provider != .openrouter {
            refreshing.insert(provider)
            let executable = AgentRegistry.builtin.descriptor(for: provider)?.cliCommand.flatMap {
                environment.launchers.resolve($0, override: environment.preferences?.document.cliPaths?[provider.rawValue])
            }
            jobs.append((provider, executable))
        }
        await withTaskGroup(of: (AgentKind, ProviderUsage?).self) { [reader] group in
            for (provider, executable) in jobs {
                group.addTask { (provider, await reader.usage(of: provider, executable: executable)) }
            }
            for await (provider, fresh) in group {
                refreshing.remove(provider)
                if let fresh { store(fresh) }
            }
        }
    }

    func showsPill(_ provider: AgentKind) -> Bool {
        AIUsage.showsPill(authenticated: authenticated.contains(provider),
                          enabled: allows(provider) && shownProviders.contains(provider))
    }

    func consumeResetCredit(_ credit: CodexResetCredit?) async -> Bool {
        guard allows(.codex), let environment, let executable = environment.launchers.resolve("codex",
            override: environment.preferences?.document.cliPaths?["codex"]),
              let fresh = await AIUsage.consumeCodexResetCredit(executable: executable, credit: credit?.id) else { return false }
        store(fresh)
        return true
    }

    private func store(_ fresh: ProviderUsage) {
        refreshing.remove(fresh.agent)
        guard allows(fresh.agent) else { return }
        lastRefresh[fresh.agent] = Date()
        if fresh.status == .ready { authenticated.insert(fresh.agent) }
        if case .unavailable(let reason) = fresh.status {
            stale.insert(fresh.agent)
            staleReason[fresh.agent] = reason
        } else {
            stale.remove(fresh.agent)
            staleReason[fresh.agent] = nil
        }
        if let previous = usage[fresh.agent], fresh.status == .ready,
           environment?.preferences?.document.notifyLimitReset != false {
            for window in AIUsage.resets(from: previous, to: fresh) {
                environment?.notifier.post(
                    title: String(format: String(localized: "usage.limitReset"), AgentLabels.name(for: fresh.agent.rawValue)),
                    body: String(format: String(localized: "usage.limitReset.body"),
                                 UsageFormat.windowName(window.label)), agent: fresh.agent.rawValue)
            }
        }
        usage[fresh.agent] = AIUsage.retainedReading(previous: usage[fresh.agent], fresh: fresh)
    }
}
