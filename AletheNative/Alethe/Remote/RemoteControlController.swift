import AletheAgents
import AletheModel
import AletheRemote
import AletheTerminal
import Foundation
import Observation
import Synchronization

@Observable
@MainActor
final class RemoteControlController {
    private(set) var isEnabled = false
    private(set) var info: RemoteInfo?
    private(set) var tailscale: RemoteTailscaleStatus?
    let computers = LinkedComputersController()
    @ObservationIgnored var linksPolicyTask: Task<Void, Never>?
    @ObservationIgnored var linksPolicy = LinkedRemoteControlPolicy()

    @ObservationIgnored weak var environment: AppEnvironment?
    @ObservationIgnored var service: RemoteControlService?
    @ObservationIgnored private var eventsTask: Task<Void, Never>?
    @ObservationIgnored private var contactTask: Task<Void, Never>?
    @ObservationIgnored private var queue: Task<Void, Never>?
    @ObservationIgnored private let retries = RemoteStartRetries()
    @ObservationIgnored private var pushed: RemoteControlSettings?
    @ObservationIgnored private let sharedIDs = SharedTabIDs()

    func start(environment: AppEnvironment, folder: URL) {
        guard service == nil else { return }
        self.environment = environment
        let hub = RemoteHub(resolver: Self.resolver)
        computers.start(environment: environment, folder: folder) { await hub.info().httpURL }
        let service = RemoteControlService(
            hub: hub,
            terminals: RemoteTerminalBridge(backend: Self.terminalBackend(environment, shared: sharedIDs)),
            workspace: RemoteAppWorkspace(environment: environment),
            assets: RemoteClientBundle(),
            orchestration: RemoteAppOrchestration(environment: environment),
            computers: computers.host, computerDesk: computers.desk
        )
        self.service = service
        eventsTask = Task { [weak self] in
            for await event in service.events {
                self?.handle(event)
            }
        }
        observeSettings()
        observeSharing()
        linkedComputersChanged()
        if servesComputers { setEnabled(true) }
        contactTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard let self else { return }
                guard self.isEnabled else { continue }
                self.enqueue { await $0.followAddress() }
                await self.queue?.value
                await self.computers.refreshStatuses()
            }
        }
    }

    func linkedComputersChanged() {
        computers.reload()
        reconcileComputerControl()
        let hasComputers = computers.pluginEnabled && !computers.computers.isEmpty
        enqueue { service in
            await service.setHasLinkedComputers(hasComputers)
            return await service.info()
        }
    }

    func stop() async {
        linksPolicyTask?.cancel()
        computers.stop()
        contactTask?.cancel()
        retries.stop()
        queue?.cancel()
        queue = nil
        isEnabled = false
        guard let service else { return }
        await service.stop()
        info = await service.info()
    }

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        retries.stop()
        enqueue { await $0.setEnabled(enabled) }
    }

    func openPairing() {
        enqueue { await $0.openPairing() }
    }

    func closePairing() {
        enqueue { await $0.closePairing() }
    }

    func revoke(deviceID: Int) {
        enqueue { await $0.revoke(deviceID: deviceID) }
    }

    func revokeAll() {
        enqueue { await $0.revokeAll() }
    }

    func refresh() {
        enqueue { await $0.info() }
    }

    func refreshTailscale() {
        Task { tailscale = await RemoteHost.tailscaleStatus() }
    }

    func setShared(_ pane: PaneID, _ shared: Bool) {
        environment?.workspace?.update { $0.setRemoteShared(pane, shared) }
    }

    func snapshot() -> RemoteWorkspaceSnapshot {
        guard let environment, let document = environment.workspace?.document else {
            return RemoteWorkspaceSnapshot(groups: [], projects: [])
        }
        return RemoteAppWorkspace.snapshot(of: document, names: environment.terminals)
    }

    #if DEBUG
    func emitForTesting(_ event: RemoteEvent) {
        service?.hub.emit(event)
    }
    #endif

    private func enqueue(_ operation: @escaping @Sendable (RemoteControlService) async -> RemoteInfo) {
        guard let service else { return }
        let previous = queue
        queue = Task { [weak self] in
            await previous?.value
            guard !Task.isCancelled else { return }
            let info = await operation(service)
            guard let self, !Task.isCancelled else { return }
            let hasMoved = info.httpURL != nil && info.httpURL != self.info?.httpURL
            self.info = info
            if hasMoved { Task { await self.computers.refreshStatuses() } }
            self.isEnabled = info.enabled
            await self.computers.updatePresence()
            if info.enabled { self.retries.stop() }
        }
    }

    var settings: RemoteControlSettings {
        let remote = environment?.preferences?.document.remoteSettings ?? RemotePreferences()
        return RemoteControlSettings(maxDevices: remote.maxDevices, sessionExpirySecs: remote.sessionExpirySecs,
                                     readOnly: remote.readOnly, allowShellInput: remote.allowShellInput,
                                     reachMode: remote.useTailscale ? .tailscale : .lan)
    }

    private var servesComputers: Bool {
        computers.pluginEnabled
            && environment?.preferences?.document.remoteSettings.allowComputerControl == true
            && !computers.computers.isEmpty
    }

    private func observeSettings() {
        let current = withObservationTracking {
            _ = environment?.preferences?.document.remoteSettings.allowComputerControl
            return settings
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeSettings() }
        }
        reconcileComputerControl()
        guard current != pushed else { return }
        pushed = current
        enqueue { service in
            await service.apply(current)
            return await service.info()
        }
    }

    private func observeSharing() {
        let ids = withObservationTracking {
            Set(environment?.workspace?.document.remoteSharedTerminals.map(\.tab.id.rawValue) ?? [])
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeSharing() }
        }
        sharedIDs.set(ids)
    }

    private func handle(_ event: RemoteEvent) {
        guard let notifier = environment?.notifier else { return }
        if case .message(let message) = event {
            let tab = TabID(rawValue: message.terminalID)
            let known = environment?.workspace?.document.paneHolding(tab) != nil
            notifier.post(title: String(format: String(localized: "remote.notify.message"), message.deviceName),
                          body: message.preview, tab: known ? tab : nil)
        } else if case .startFailed = event {
            isEnabled = false
            if !retries.isTrying {
                notifier.post(title: String(localized: "remote.notify.startFailed.title"),
                              body: String(localized: "remote.notify.startFailed.body"))
            }
            refresh()
            if servesComputers { retries.schedule { [weak self] in self?.enqueue { await $0.setEnabled(true) } } }
        } else if case .openAgent(let request) = event {
            openAgent(request)
        } else if case .autoDisabled = event {
            isEnabled = false
            notifier.post(title: String(localized: "remote.notify.autoDisabled.title"),
                          body: String(localized: "remote.notify.autoDisabled.body"))
            refresh()
        }
    }

    private static var resolver: RemoteHostResolver {
        #if DEBUG
        let defaults = UserDefaults.standard
        let isTest = defaults.string(forKey: "AletheUITestSeed") != nil
        if let host = defaults.string(forKey: "AletheRemoteHost") ?? (isTest ? "127.0.0.1" : nil) {
            return RemoteHostResolver(lanAddress: { host }, tailscaleAddress: { host })
        }
        #endif
        return .system
    }

    private static func terminalBackend(_ environment: AppEnvironment, shared: SharedTabIDs) -> RemoteTerminalBridge.Backend {
        let terminals = environment.terminals
        let relay = terminals.output
        return RemoteTerminalBridge.Backend(
            write: { [weak environment] id, bytes in
                await MainActor.run {
                    let tab = TabID(rawValue: id)
                    guard environment?.workspace?.document.paneHolding(tab) != nil else { return .notFound }
                    return terminals.typeInput(String(decoding: bytes, as: UTF8.self), into: tab) ? .written : .notRunning
                }
            },
            size: { id in
                await MainActor.run { terminals.gridSize(of: TabID(rawValue: id)) }
                    .map { RemoteTerminalSize(cols: Int($0.columns), rows: Int($0.rows)) }
            },
            scrollback: { [weak environment] id, maxBytes in
                let tab = TabID(rawValue: id)
                let file = await MainActor.run { terminals.scrollbackFile(of: tab) ?? environment?.scrollbackFile(for: tab) }
                guard let file else { return Data() }
                return await TerminalRegistry.scrollbackTail(file, maxBytes: maxBytes)
            },
            observe: { handler in
                let id = relay.observe { event in
                    if case .data(let tab, let data) = event {
                        guard shared.contains(tab.rawValue) else { return }
                        handler(.data(terminalID: tab.rawValue, bytes: data))
                    } else if case .exit(let tab, let reason) = event {
                        guard shared.contains(tab.rawValue) else { return }
                        handler(.exit(terminalID: tab.rawValue, reason: reason))
                    }
                }
                return { relay.remove(id) }
            }
        )
    }
}

final class SharedTabIDs: Sendable {
    private let ids = Mutex<Set<String>>([])

    func set(_ value: Set<String>) { ids.withLock { $0 = value } }
    func contains(_ id: String) -> Bool { ids.withLock { $0.contains(id) } }
}
