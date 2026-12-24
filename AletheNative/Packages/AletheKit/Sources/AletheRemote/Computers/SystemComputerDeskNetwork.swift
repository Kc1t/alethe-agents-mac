import Foundation
import Network

@MainActor
public final class SystemComputerDeskNetwork: ComputerDeskNetwork {
    private static let maximumConnections = 8
    private static let socketTimeout: Duration = .seconds(5)
    private var runID = UUID()
    private var listener: NWListener?
    private var sockets: [UUID: RemoteSocket] = [:]
    private var discovery: ComputerDeskDiscovery?
    private var configuration: ComputerDeskNetworkConfiguration?

    public init() {}

    public func start(_ configuration: ComputerDeskNetworkConfiguration) async throws {
        stop()
        guard let host = ComputerDesk.localAddress(configuration.localAddress),
              RemoteHost.isOwnAddress(configuration.localAddress) else {
            throw ComputerLinkError(.unreachable, "No local network address")
        }
        self.configuration = configuration
        let token = runID
        for number in ComputerDeskWire.ports {
            guard token == runID else { throw CancellationError() }
            guard let port = NWEndpoint.Port(rawValue: number) else { continue }
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(host: NWEndpoint.Host(host), port: port)
            parameters.allowLocalEndpointReuse = false
            guard let candidate = try? NWListener(using: parameters) else { continue }
            listener = candidate
            candidate.newConnectionHandler = { [weak self] connection in
                Task { @MainActor in self?.accept(connection) }
            }
            let isReady = await ready(candidate)
            guard token == runID else {
                candidate.cancel()
                throw CancellationError()
            }
            guard isReady else {
                candidate.cancel()
                continue
            }
            let discovery = ComputerDeskDiscovery(configuration: configuration, port: number)
            do { try discovery.start() } catch {
                stop()
                throw error
            }
            self.discovery = discovery
            return
        }
        stop()
        throw ComputerLinkError(.unreachable, "link requests could not be heard: ports 9361-9380 are in use")
    }

    public func setBrowsing(_ browsing: ComputerDeskBrowsing) { discovery?.setBrowsing(browsing) }
    public func repeatAnnouncement() throws { try discovery?.repeatAnnouncement() }

    public func stop() {
        runID = UUID()
        listener?.cancel()
        listener = nil
        discovery?.stop()
        discovery = nil
        configuration = nil
        for socket in sockets.values { socket.cancel() }
        sockets = [:]
    }

    private func ready(_ listener: NWListener) async -> Bool {
        let once = OnceFlag()
        return await withCheckedContinuation { continuation in
            listener.stateUpdateHandler = { state in
                if case .ready = state, once.claim() { continuation.resume(returning: true) }
                if case .failed = state, once.claim() { continuation.resume(returning: false) }
                if case .cancelled = state, once.claim() { continuation.resume(returning: false) }
                if case .waiting = state, once.claim() { continuation.resume(returning: false) }
            }
            listener.start(queue: .global())
        }
    }

    private func accept(_ connection: NWConnection) {
        guard sockets.count < Self.maximumConnections, let configuration else {
            connection.cancel()
            return
        }
        let id = UUID()
        let socket = RemoteSocket(connection, queue: .global())
        sockets[id] = socket
        Task { [weak self] in
            await self?.serve(socket, configuration: configuration)
            socket.close()
            self?.sockets.removeValue(forKey: id)
        }
    }

    private func serve(_ socket: RemoteSocket, configuration: ComputerDeskNetworkConfiguration) async {
        guard await socket.start(timeout: Self.socketTimeout) else { return }
        do {
            let request = try await read(socket)
            let paths = [ComputerDeskWire.ask, ComputerDeskWire.show, ComputerDeskWire.result]
            let response: RemoteResponse
            if request.method == "POST", paths.contains(request.path) {
                response = await configuration.route(request)
            } else {
                response = .error(404, "Not found")
            }
            try await socket.send(Data(response.head().utf8) + response.body, timeout: Self.socketTimeout)
        } catch {
            socket.cancel()
        }
    }

    private func read(_ socket: RemoteSocket) async throws -> RemoteRequest {
        var reader = RemoteHTTPReader()
        let deadline = ContinuousClock.now + Self.socketTimeout
        while ContinuousClock.now < deadline {
            let chunk = try await socket.receive(maximumLength: RemoteLimits.maxBody, timeout: deadline - .now)
            let outcome = reader.append(chunk.data ?? Data())
            if case .complete(let head, let body) = outcome,
               let request = RemoteHTTPReader.request(head: head, body: body, peerAddress: socket.peerAddress) {
                return request
            }
            if case .failed = outcome { throw RemoteRequestError.malformed }
            if chunk.complete { throw RemoteRequestError.closedEarly }
        }
        throw RemoteSocketError.timedOut
    }
}
