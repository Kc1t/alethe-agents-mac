@testable import AletheRemote
import Foundation
import Testing

@Suite @MainActor struct ComputerDeskRegressionTests {
    @Test func anExpiredIncomingRequestDisappearsOnTheLifecycleTickWithoutAPersonAction() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        try await first.desk.link(second.peer)
        #expect(second.desk.incoming != nil)
        second.advance(120)
        await second.desk.settleNetwork()
        #expect(second.desk.incoming == nil)
        #expect(second.store.computers.isEmpty)
    }

    @Test func theStoredLinkUsesTheSameTimestampPrecisionAsTheWireFile() throws {
        let bus = ComputerDeskBus()
        let machine = ComputerDeskMachine("Computer", address: "192.0.2.1", bus: bus)
        let computer = LinkedComputer(id: "link", machineId: "peer", name: "Desktop", platform: "linux",
                                      url: "http://192.0.2.2:9340", linkedAt: Date(timeIntervalSince1970: 1.75),
                                      secret: "test-secret")
        try machine.store.add(computer)
        let reopened = LinkedComputerStore(folder: machine.folder)
        #expect(reopened.computers == machine.store.computers)
        #expect(reopened.computers.first?.linkedAt == Date(timeIntervalSince1970: 1))
    }

    @Test func theAgentClientRefusesLocallyWithTheSameDisabledMessageAsTheBaseline() async {
        let bus = ComputerDeskBus()
        let machine = ComputerDeskMachine("Computer", address: "192.0.2.1", bus: bus)
        let client = machine.client.gated(machine.desk.gate)
        let computer = LinkedComputer(id: "link", machineId: "peer", name: "Desktop", platform: "linux",
                                      url: "http://192.0.2.2:9340", linkedAt: Date(), secret: "test-secret")
        do throws(ComputerLinkError) {
            _ = try await client.call(computer, tool: "alethe_terminals")
            Issue.record("The disabled plugin allowed a remote call")
        } catch {
            #expect(error.reason == .refused)
            #expect(error.message == ComputerLinkGate.disabledHere)
        }
    }
}
