@testable import AletheRemote
import Foundation
import Testing

@Suite @MainActor struct ComputerDeskLimitsTests {
    @Test func sixRequestsPerAddressInFiveMinutesAreAllowed() async throws {
        let bus = ComputerDeskBus()
        let machine = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await machine.desk.enable()
        for _ in 0..<6 { #expect(await machine.ask().status == 200) }
        #expect(await machine.ask().status == 429)
        machine.advance(300)
        #expect(await machine.ask().status == 200)
    }

    @Test func onlyOneIncomingRequestIsOpenExceptForItsOwnReplacement() async throws {
        let bus = ComputerDeskBus()
        let machine = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await machine.desk.enable()
        #expect(await machine.ask().status == 200)
        #expect(await machine.ask().status == 200)
        #expect(await machine.ask("other").status == 429)
        #expect(await machine.ask(from: "192.0.2.4").status == 429)
        machine.advance(10)
        #expect(await machine.ask("other").status == 200)
    }

    @Test func showingTheCommitmentAfterTenSecondsIsRefused() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        bus.tamper = { request in
            if request.path == ComputerDeskWire.show { second.advance(10) }
            return request
        }
        await #expect(throws: (any Error).self) { try await first.desk.link(second.peer) }
        #expect(second.desk.incoming == nil)
        #expect(second.store.computers.isEmpty)
    }

    @Test func requestsExpireAfterTwoMinutesOnEitherSide() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        try await first.desk.link(second.peer)
        second.advance(120)
        await second.desk.acceptIncoming()
        await first.desk.poll()
        #expect(first.desk.outgoing?.progress == .expired)
        #expect(second.desk.incoming == nil)
        try await first.desk.link(second.peer)
        first.advance(120)
        await first.desk.poll()
        #expect(first.desk.outgoing?.progress == .expired)
        #expect(first.store.computers.isEmpty)
        #expect(second.store.computers.isEmpty)
    }

    @Test func onlyTheAddressThatAskedCanContinue() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        bus.tamper = { request in
            guard request.path == ComputerDeskWire.show else { return request }
            return RemoteRequest(method: "POST", target: request.path, body: request.body,
                                 peerAddress: "192.0.2.3")
        }
        await #expect(throws: (any Error).self) { try await first.desk.link(second.peer) }
        #expect(second.desk.incoming == nil)
    }

    @Test func theNinthDistinctComputerIsRefusedButAnExistingOneCanReplaceItsLink() async throws {
        let bus = ComputerDeskBus()
        let machine = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await machine.desk.enable()
        for number in 0..<8 {
            try machine.store.add(LinkedComputer(
                id: "link-\(number)", machineId: "machine-\(number)", name: "Computer", platform: "linux",
                url: nil, linkedAt: Date(), secret: "test-secret"
            ))
        }
        #expect(await machine.ask("ninth").status == 409)
        #expect(await machine.ask("machine-0").status == 200)
    }
}
