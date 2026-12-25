import AletheIntegrations
import AletheModel
import AletheOrchestrator
import AletheRemote
import Foundation
import Observation

@Observable
@MainActor
final class LinkedComputersController {
    var computers: [LinkedComputer] { desk?.linked ?? [] }
    private(set) var statuses: [String: LinkedComputerStatus] = [:]
    private(set) var isLinking = false
    private(set) var linkError: String?
    private(set) var pluginEnabled = false
    private(set) var screen = ComputerDesk.ScreenState.closed
    private(set) var desk: ComputerDesk?
    let gate = ComputerLinkGate()
    private(set) var localAddress: String?

    @ObservationIgnored private(set) var calls: AppLinkedComputerCalls?
    @ObservationIgnored private(set) var host: ComputerLinkHost?
    @ObservationIgnored private weak var environment: AppEnvironment?
    @ObservationIgnored private var presence: Task<Void, Never>?
    @ObservationIgnored private var activation: Task<Void, Never>?

    func start(environment: AppEnvironment, folder: URL, ownURL: @escaping @Sendable () async -> String?) {
        self.environment = environment
        let store = LinkedComputerStore(folder: folder)
        let identity = ComputerIdentity(name: Host.current().localizedName ?? ComputerIdentity.systemName)
            .resolvingLocalName()
        let client = ComputerLinkClient(store: store, identity: identity, ownURL: ownURL, gate: gate)
        calls = AppLinkedComputerCalls(store: store, identity: identity, client: client, gate: gate)
        var configuration = ComputerDesk.Configuration()
        configuration.gate = gate
        configuration.ownURL = { [weak environment] in environment?.remoteControl.info?.httpURL }
        configuration.changed = { [weak environment] in environment?.remoteControl.linkedComputersChanged() }
        desk = ComputerDesk(store: store, identity: identity, client: client, configuration: configuration)
        host = ComputerLinkHost(store: store, identity: identity, handler: ComputerLinkHandler(
            isAllowed: { [weak environment] in
                await environment?.preferences?.document.remoteSettings.allowComputerControl == true
            },
            call: { [weak environment] link, tool, arguments in
                guard let control = await environment?.orchestrator.linkedComputerControl else {
                    throw OrchestratorToolError("Alethe has no workspace open")
                }
                return try await control.callFromLinkedComputer(link, tool: tool, arguments: arguments)
            },
            changed: { [weak environment] in await environment?.remoteControl.linkedComputersChanged() }
        ), gate: gate)
        if pluginEnabled { activate() }
        followPresence()
    }

    func activate() {
        pluginEnabled = true
        activation?.cancel()
        activation = Task { [weak self] in
            guard let self, self.pluginEnabled, !Task.isCancelled else { return }
            await self.desk?.enable()
            await self.updatePresence()
            self.environment?.remoteControl.linkedComputersChanged()
        }
    }

    func deactivate() {
        pluginEnabled = false
        screen = .closed
        activation?.cancel()
        desk?.disable()
        statuses = [:]
        environment?.remoteControl.linkedComputersChanged()
        if let request = environment?.editorRequest, case .computers = request { environment?.editorRequest = nil }
    }

    func reload() { desk?.reload() }

    func setScreen(_ screen: ComputerDesk.ScreenState) {
        self.screen = screen
        Task { await updatePresence() }
    }

    func updatePresence() async {
        guard let environment, let desk else { return }
        let address = await Task.detached(priority: .utility) { RemoteHost.localIP() }.value
        let remote = environment.preferences?.document.remoteSettings
        localAddress = address == "127.0.0.1" ? nil : address
        await desk.setPresence(screen: screen, remote: environment.remoteControl.isEnabled ? .on : .off,
                               localAddress: address, mode: remote?.useTailscale == true ? .tailscale : .lan)
    }

    func stop() {
        presence?.cancel()
        activation?.cancel()
        desk?.disable()
    }

    private func followPresence() {
        presence = Task { [weak self] in
            while !Task.isCancelled {
                await self?.updatePresence()
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
            }
        }
    }

    func refreshStatuses() async {
        guard pluginEnabled, let calls, !computers.isEmpty else { return }
        let found = await calls.statuses()
        guard pluginEnabled else { return }
        statuses = Dictionary(found.map { ($0.id, $0) }) { $1 }
    }

    func link(_ text: String) async -> Bool {
        await perform { try await $0.link(text) }
    }

    func link(_ peer: NearbyComputer) async {
        _ = await perform { try await $0.link(peer) }
    }

    func remove(_ computer: LinkedComputer) async {
        _ = await perform { try await $0.remove(computer) }
    }

    private func perform(_ operation: (ComputerDesk) async throws -> Void) async -> Bool {
        guard let desk, !isLinking else { return false }
        isLinking = true
        defer { isLinking = false }
        do {
            try await operation(desk)
            linkError = nil
            return true
        } catch {
            let failure = error as? ComputerLinkError
            linkError = failure.map(ComputersText.error) ?? String(localized: "computers.errorRefused")
            return false
        }
    }
}

struct AppLinkedComputerCalls: LinkedComputerCalls {
    let store: LinkedComputerStore
    let identity: ComputerIdentity
    let client: ComputerLinkClient
    let gate: ComputerLinkGate

    var thisComputer: (name: String, platform: String) { (identity.name, identity.platform) }

    func statuses() async -> [LinkedComputerStatus] {
        guard gate.isEnabled else { return [] }
        return await withTaskGroup(of: LinkedComputerStatus.self) { group in
            let computers = store.computers
            for computer in computers {
                group.addTask { await status(of: computer) }
            }
            let found = await group.reduce(into: [String: LinkedComputerStatus]()) { $0[$1.id] = $1 }
            return computers.compactMap { found[$0.id] }
        }
    }

    private func status(of computer: LinkedComputer) async -> LinkedComputerStatus {
        var status = LinkedComputerStatus(id: computer.id, name: computer.name, platform: computer.platform,
                                          isOnline: false)
        do throws(ComputerLinkError) {
            status.allowsControl = try await client.allowsControl(computer)
            status.isOnline = true
        } catch {
            status.problem = error.isSilence ? nil : error.message
        }
        return status
    }

    func call(_ computer: String, tool: String, arguments: OrderedJSONObject) async throws -> LinkedComputerAnswer {
        guard gate.isEnabled else { throw OrchestratorToolError(ComputerLinkGate.disabledHere) }
        guard let target = store.computer(computer) else {
            throw OrchestratorToolError("no linked computer is called \(computer): call alethe_computers")
        }
        do throws(ComputerLinkError) {
            let reply = try await client.call(target, tool: tool, arguments: arguments)
            return LinkedComputerAnswer(name: target.name, reply: reply)
        } catch {
            throw OrchestratorToolError(error.message)
        }
    }
}
