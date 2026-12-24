import Foundation

@MainActor
final class ComputerDeskDNSLookup {
    weak var discovery: ComputerDeskDiscovery?
    let name: String
    let generation: UUID
    let token: UUID
    let caller: ComputerDeskWire.Caller?
    let port: UInt16?

    init(discovery: ComputerDeskDiscovery, name: String, generation: UUID,
         caller: ComputerDeskWire.Caller? = nil, port: UInt16? = nil) {
        self.discovery = discovery
        self.name = name
        self.generation = generation
        self.token = UUID()
        self.caller = caller
        self.port = port
    }
}
