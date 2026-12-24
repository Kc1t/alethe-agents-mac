import AletheIntegrations
@testable import AletheRemote
import Foundation
import Testing

@Suite @MainActor struct ComputerDeskProtocolTests {
    @Test func aRepeatedResultReturnsTheSameLinkInsteadOfCreatingAnother() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        try await first.desk.link(second.peer)
        let request = try #require(first.desk.sent)
        first.desk.confirmOutgoing()
        await second.desk.acceptIncoming()
        await first.desk.poll()
        let id = try #require(second.store.computers.first?.id)
        let again = try await first.desk.say(request, .same)
        #expect(again["id"]?.stringValue == id)
        #expect(second.store.computers.count == 1)
        let link = try #require(first.store.computers.first)
        try await first.desk.remove(link)
        #expect(first.desk.linked.isEmpty)
        #expect(second.store.computers.isEmpty)
        #expect(second.desk.linked.isEmpty)
    }

    @Test func linkingAgainReplacesTheExistingLinkOnBothSides() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        for _ in 0..<2 {
            try await first.desk.link(second.peer)
            first.desk.confirmOutgoing()
            await second.desk.acceptIncoming()
            await first.desk.poll()
        }
        #expect(first.store.computers.count == 1)
        #expect(second.store.computers.count == 1)
        #expect(first.store.computers.first?.id == second.store.computers.first?.id)
    }

    @Test func unknownVersionsAndSelfRequestsUseTheContractStatusCodes() async throws {
        let bus = ComputerDeskBus()
        let machine = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await machine.desk.enable()
        let caller = ComputerDeskWire.Caller(machineId: "visitor", name: "Visitor", platform: "linux")
        let ask = ComputerDeskWire.Ask(version: 2, computer: caller,
                                       commitment: Data(repeating: 1, count: 32).base64EncodedString())
        let request = RemoteRequest(method: "POST", target: ComputerDeskWire.ask,
                                    body: try JSONEncoder().encode(ask), peerAddress: "192.0.2.3")
        #expect(await machine.ports.route(request).status == 404)
        #expect(await machine.ask(machine.store.machineID).status == 400)
        let malformed = RemoteRequest(method: "POST", target: ComputerDeskWire.ask,
                                      body: Data("{}".utf8), peerAddress: "192.0.2.3")
        #expect(await machine.ports.route(malformed).status == 401)
    }
}
