import AletheIntegrations
@testable import AletheRemote
import CryptoKit
import Foundation
import Synchronization

@MainActor
final class ComputerDeskBus {
    var routes: [String: @MainActor () -> (any RemoteRouter)?] = [:]
    var networks: [String: ComputerDeskMemoryNetwork] = [:]
    var tamper: (@MainActor (RemoteRequest) -> RemoteRequest)?
    var lostAnswers = 0

    func send(_ request: URLRequest, from address: String) async throws -> (status: Int, body: Data) {
        guard let host = request.url?.host(), let router = routes[host]?() else {
            throw URLError(.cannotConnectToHost)
        }
        let incoming = RemoteRequest(method: request.httpMethod ?? "POST", target: request.url?.path ?? "",
                                     body: request.httpBody ?? Data(), peerAddress: address)
        let response = await router.route(tamper?(incoming) ?? incoming)
        if lostAnswers > 0 {
            lostAnswers -= 1
            throw URLError(.networkConnectionLost)
        }
        return (response.status, response.body)
    }

    func publish() async {
        for network in networks.values {
            guard network.browsing, let own = network.configuration else { continue }
            let peers = networks.values.compactMap { network -> NearbyComputer? in
                guard let configuration = network.configuration else { return nil }
                return NearbyComputer(
                    machineID: configuration.machineID, name: configuration.identity.name,
                    platform: configuration.identity.platform, address: "http://\(configuration.localAddress):9361"
                )
            }
            await own.found(peers)
        }
    }
}

@MainActor
final class ComputerDeskMemoryNetwork: ComputerDeskNetwork {
    weak var bus: ComputerDeskBus?
    var configuration: ComputerDeskNetworkConfiguration?
    var browsing = false
    var repeats = 0
    var stops = 0

    init(_ bus: ComputerDeskBus) { self.bus = bus }

    func start(_ configuration: ComputerDeskNetworkConfiguration) async throws {
        self.configuration = configuration
        bus?.networks[configuration.localAddress] = self
    }

    func setBrowsing(_ browsing: ComputerDeskBrowsing) { self.browsing = browsing == .active }
    func repeatAnnouncement() throws { repeats += 1 }

    func stop() {
        if let configuration { bus?.networks.removeValue(forKey: configuration.localAddress) }
        configuration = nil
        browsing = false
        stops += 1
    }
}

@MainActor
final class ComputerDeskMachine {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let clock = ComputerDeskClock()
    let store: LinkedComputerStore
    let desk: ComputerDesk
    let host: ComputerLinkHost
    let hub: RemoteHub
    let router: ComputerLinkRouter
    let client: ComputerLinkClient
    let network: ComputerDeskMemoryNetwork
    let address: String

    init(_ name: String, address: String, bus: ComputerDeskBus) {
        self.address = address
        store = LinkedComputerStore(folder: folder)
        network = ComputerDeskMemoryNetwork(bus)
        let identity = ComputerIdentity(name: name)
        let client = ComputerLinkClient(store: store, identity: identity, ownURL: { nil }, transport: { request in
            try await bus.send(request, from: address)
        })
        self.client = client
        var configuration = ComputerDesk.Configuration()
        configuration.automaticPolling = false
        configuration.network = network
        configuration.now = { [clock] in clock.now.withLock { $0 } }
        desk = ComputerDesk(store: store, identity: identity, client: client, configuration: configuration)
        host = ComputerLinkHost(store: store, identity: identity,
                                handler: ComputerLinkHandler(isAllowed: { true }, call: { _, _, _ in .object([:]) },
                                                             changed: {}), gate: configuration.gate)
        hub = RemoteHub()
        router = ComputerLinkRouter(hub: hub, computers: host, next: ComputerDeskFallback(), desk: desk)
        bus.routes[address] = { [weak self] in self?.ports }
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    var ports: ComputerDeskPorts { ComputerDeskPorts(desk: desk, remoteControl: router) }

    var peer: NearbyComputer {
        NearbyComputer(machineID: store.machineID, name: desk.identity.name,
                       platform: desk.identity.platform, address: "http://\(address):9361")
    }

    func advance(_ seconds: TimeInterval) { clock.now.withLock { $0 = $0.addingTimeInterval(seconds) } }

    func ask(_ caller: String = "visitor", from: String = "192.0.2.3") async -> RemoteResponse {
        let own = ComputerDeskWire.Caller(machineId: caller, name: "Visitor", platform: "linux")
        let body = ComputerDeskWire.Ask(
            version: ComputerDeskWire.version, computer: own,
            commitment: Data(repeating: 1, count: ComputerLinkHandshake.valueBytes).base64EncodedString()
        )
        return await ports.route(RemoteRequest(method: "POST", target: ComputerDeskWire.ask,
                                               body: (try? JSONEncoder().encode(body)) ?? Data(), peerAddress: from))
    }
}

final class ComputerDeskClock: Sendable {
    let now = Mutex(Date())
}

struct ComputerDeskPorts: RemoteRouter {
    let desk: ComputerDesk
    let remoteControl: ComputerLinkRouter

    func route(_ request: RemoteRequest) async -> RemoteResponse {
        if let response = await desk.route(request) { return response }
        return await remoteControl.route(request)
    }
}

private struct ComputerDeskFallback: RemoteRouter {
    func route(_ request: RemoteRequest) async -> RemoteResponse { .error(404, "Not found") }
}
