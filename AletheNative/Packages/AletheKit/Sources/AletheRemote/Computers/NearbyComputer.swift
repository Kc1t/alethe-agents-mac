import Foundation

public struct NearbyComputer: Identifiable, Equatable, Sendable {
    public let machineID: String
    public let name: String
    public let platform: String
    public let address: String
    public var id: String { machineID }

    public init(machineID: String, name: String, platform: String, address: String) {
        self.machineID = machineID
        self.name = name
        self.platform = platform
        self.address = address
    }
}
