import Foundation
import Observation

@Observable
@MainActor
public final class ComputerDesk {
    public enum ScreenState { case open, closed }
    public enum RemoteState { case on, off }

    public internal(set) var linked: [LinkedComputer] = []
    public internal(set) var found: [NearbyComputer] = []
    public internal(set) var outgoing: ComputerLinkRequest?
    public internal(set) var incoming: ComputerLinkRequest?
    public internal(set) var networkError: String?
    public internal(set) var isEnabled = false
    public let gate: ComputerLinkGate
    public let identity: ComputerIdentity

    @ObservationIgnored let store: LinkedComputerStore
    @ObservationIgnored let client: ComputerLinkClient
    @ObservationIgnored let clock: @Sendable () -> Date
    @ObservationIgnored let ownURL: @MainActor () -> String?
    @ObservationIgnored let changed: @MainActor () async -> Void
    @ObservationIgnored let network: any ComputerDeskNetwork
    @ObservationIgnored var received: ComputerDeskIncoming?
    @ObservationIgnored var sent: ComputerDeskOutgoing?
    @ObservationIgnored var asks: [String: [Date]] = [:]
    @ObservationIgnored var generation = UUID()
    @ObservationIgnored var timer: Task<Void, Never>?
    @ObservationIgnored var following: Task<Void, Never>?
    @ObservationIgnored var screenOpen = false
    @ObservationIgnored var remoteOn = false
    @ObservationIgnored var localAddress: String?
    @ObservationIgnored var runningAddress: String?
    @ObservationIgnored var saidAt = Date.distantPast
    @ObservationIgnored var settling = false
    @ObservationIgnored var polling = false
    @ObservationIgnored let automaticPolling: Bool

    public init(
        store: LinkedComputerStore, identity: ComputerIdentity, client: ComputerLinkClient,
        configuration: Configuration = Configuration()
    ) {
        self.store = store
        self.identity = identity.resolvingLocalName()
        self.client = client.gated(configuration.gate)
        gate = configuration.gate
        clock = configuration.now
        ownURL = configuration.ownURL
        changed = configuration.changed
        network = configuration.network ?? SystemComputerDeskNetwork()
        automaticPolling = configuration.automaticPolling
        linked = store.computers
    }

    public struct Configuration {
        public var gate = ComputerLinkGate()
        public var now: @Sendable () -> Date = { Date() }
        public var ownURL: @MainActor () -> String? = { nil }
        public var changed: @MainActor () async -> Void = {}
        public var network: (any ComputerDeskNetwork)?
        public var automaticPolling = true

        public init() {}
    }

    public func enable() async {
        isEnabled = true
        gate.enable()
        reload()
        startTimer()
        await settleNetwork()
    }

    public func disable() {
        gate.disable()
        isEnabled = false
        screenOpen = false
        generation = UUID()
        received = nil
        sent = nil
        incoming = nil
        outgoing = nil
        found = []
        timer?.cancel()
        timer = nil
        following?.cancel()
        following = nil
        network.stop()
        runningAddress = nil
        networkError = nil
    }

    public func setPresence(
        screen: ScreenState, remote: RemoteState, localAddress: String?, mode: RemoteReachMode
    ) async {
        let screenOpen = screen == .open
        let remoteOn = remote == .on
        self.screenOpen = screenOpen
        self.remoteOn = remoteOn
        self.localAddress = mode == .lan ? Self.localAddress(localAddress) : nil
        if !screenOpen { found = [] }
        await settleNetwork()
    }

    public func link(_ text: String) async throws {
        try requireEnabled()
        let token = generation
        _ = try await client.link(text)
        guard token == generation else { return }
        reload()
        await changed()
    }

    public func remove(_ computer: LinkedComputer) async throws {
        try requireEnabled()
        await client.remove(computer)
        reload()
        await changed()
    }

    public func confirmOutgoing() {
        guard isEnabled, outgoing?.progress == .comparing else { return }
        outgoing?.progress = .waiting
    }

    public func acceptIncoming() async {
        refreshIncoming()
        guard isEnabled, var request = received, request.isOpen(at: clock()),
              request.agreement != nil else { return }
        guard case .shown = request.stage else { return }
        request.stage = .accepted
        received = request
        refreshIncoming()
        await settleNetwork()
    }

    public func refuseIncoming() {
        refreshIncoming()
        guard isEnabled, var request = received, request.isOpen(at: clock()),
              request.agreement != nil else { return }
        request.stage = .refused
        received = request
        refreshIncoming()
    }

    public var nearby: [NearbyComputer] {
        found.filter { peer in !linked.contains { $0.machineId == peer.machineID } }
    }

    public func reload() { linked = store.computers }

    func requireEnabled() throws {
        guard isEnabled, gate.isEnabled else { throw ComputerLinkError(.refused, ComputerDeskWire.off) }
    }

    func refreshIncoming() {
        guard let request = received, request.isOpen(at: clock()), let agreed = request.agreement else {
            incoming = nil
            return
        }
        let progress: ComputerLinkRequest.Progress = if case .accepted = request.stage { .waiting } else { .comparing }
        incoming = ComputerLinkRequest(
            id: request.id, name: ComputerIdentity(name: request.caller.name).name,
            platform: request.caller.platform, code: agreed.code,
            expiresAt: request.started.addingTimeInterval(ComputerDeskWire.lifetime), progress: progress
        )
    }

    func caller() -> ComputerDeskWire.Caller {
        ComputerDeskWire.Caller(machineId: store.machineID, name: identity.name, platform: identity.platform)
    }

    static func localAddress(_ address: String?) -> String? {
        guard let address, let normalized = RemoteHost.normalizedIP(address),
              normalized != "127.0.0.1", normalized != "::1", normalized != "0.0.0.0", normalized != "::",
              !RemoteHost.isTailscaleRange(normalized) else { return nil }
        return normalized
    }
}
