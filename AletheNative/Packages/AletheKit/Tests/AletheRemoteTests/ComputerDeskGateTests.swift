@testable import AletheRemote
import Foundation
import Testing

@Suite @MainActor struct ComputerDeskGateTests {
    @Test func disabledRefusesEveryComputerRouteIncludingHelloAndKeepsBothLinks() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        try await first.desk.link(second.peer)
        first.desk.confirmOutgoing()
        await second.desk.acceptIncoming()
        await first.desk.poll()
        let link = try #require(first.store.computers.first)
        second.desk.disable()
        let paths = [ComputerDeskWire.ask, ComputerDeskWire.show, ComputerDeskWire.result,
                     "/api/computers/pair", "/api/computers/call", "/api/computers/hello", "/api/computers/unknown"]
        for path in paths {
            for method in ["POST", "GET"] {
                let request = RemoteRequest(method: method, target: path, peerAddress: first.address)
                let response = await second.router.route(request)
                #expect(response.status == 403)
            }
        }
        await #expect(throws: ComputerLinkError.self) { try await first.client.allowsControl(link) }
        #expect(first.store.computers == [link])
        #expect(second.store.computers.count == 1)
        #expect(second.desk.incoming == nil)
        await second.desk.enable()
        #expect(try await first.client.allowsControl(link))
        #expect(second.desk.linked.count == 1)
    }

    @Test func remoteControlNeverAnswersALinkRequest() async throws {
        let machine = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: ComputerDeskBus())
        await machine.desk.enable()
        for path in [ComputerDeskWire.ask, ComputerDeskWire.show, ComputerDeskWire.result] {
            let response = await machine.router.route(
                RemoteRequest(method: "POST", target: path, peerAddress: "192.0.2.1")
            )
            #expect(response.status == 404)
        }
        #expect(await machine.ask().status == 200)
    }

    @Test func disablingDropsOpenRequestsWithoutSavingThem() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        try await first.desk.link(second.peer)
        first.desk.disable()
        second.desk.disable()
        #expect(first.desk.outgoing == nil)
        #expect(second.desk.incoming == nil)
        #expect(first.desk.sent == nil)
        #expect(second.desk.received == nil)
        #expect(first.store.computers.isEmpty)
        #expect(second.store.computers.isEmpty)
    }

    @Test func forgedLinkedOutcomeCannotSaveBeforeLocalConfirmation() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        try await first.desk.link(second.peer)
        let sent = try #require(first.desk.sent)
        await #expect(throws: ComputerLinkError.self) {
            try await first.desk.consume(["outcome": "linked", "id": "forged"], request: sent, says: .wait)
        }
        #expect(first.store.computers.isEmpty)
    }

    @Test func disablingDuringTheAskPreventsShowingOrSaving() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        bus.tamper = { request in
            if request.path == ComputerDeskWire.ask { first.desk.disable() }
            return request
        }
        await #expect(throws: (any Error).self) { try await first.desk.link(second.peer) }
        #expect(first.desk.outgoing == nil)
        #expect(first.store.computers.isEmpty)
    }
}
