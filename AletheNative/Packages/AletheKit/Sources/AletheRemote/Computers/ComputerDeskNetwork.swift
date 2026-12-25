import Foundation

public enum ComputerDeskBrowsing: Sendable { case active, inactive }

@MainActor
public protocol ComputerDeskNetwork: AnyObject {
    func start(_ configuration: ComputerDeskNetworkConfiguration) async throws
    func setBrowsing(_ browsing: ComputerDeskBrowsing)
    func repeatAnnouncement() throws
    func stop()
}

public struct ComputerDeskNetworkConfiguration: Sendable {
    public let localAddress: String
    public let machineID: String
    public let identity: ComputerIdentity
    public let route: @Sendable (RemoteRequest) async -> RemoteResponse
    public let found: @Sendable ([NearbyComputer]) async -> Void
}
