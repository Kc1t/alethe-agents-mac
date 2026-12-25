import AletheIntegrations
@testable import AletheRemote
import Foundation
import Testing

@Suite @MainActor struct ComputerDeskFlowTests {
    @Test func bothPeopleMustConfirmBeforeBothComputersStoreTheLink() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        try await first.desk.link(second.peer)
        #expect(first.desk.outgoing?.code == second.desk.incoming?.code)
        await second.desk.acceptIncoming()
        await first.desk.poll()
        #expect(first.store.computers.isEmpty)
        #expect(second.store.computers.isEmpty)
        first.desk.confirmOutgoing()
        await first.desk.poll()
        #expect(first.desk.outgoing?.progress == .linked)
        let link = try #require(first.store.computers.first)
        let back = try #require(second.store.computers.first)
        #expect(link.id == back.id)
        #expect(link.secret == back.secret)
        #expect(link.url == "http://192.0.2.2:9340")
        first.desk.found = [second.peer]
        #expect(first.desk.nearby.isEmpty)
        #expect(back.url == "http://192.0.2.1:9340")
        #expect(LinkedComputerStore(folder: first.folder).computers == [link])
        #expect(try await first.client.allowsControl(link))
        #expect(try await second.client.allowsControl(back))
        first.desk.disable()
        second.desk.disable()
    }

    @Test func anAnswerLostAtTheEndStillLinksBoth() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        try await first.desk.link(second.peer)
        first.desk.confirmOutgoing()
        await second.desk.acceptIncoming()
        bus.lostAnswers = 1
        await first.desk.poll()
        #expect(first.desk.outgoing?.progress == .waiting)
        #expect(second.store.computers.count == 1)
        await first.desk.poll()
        #expect(first.desk.outgoing?.progress == .linked)
        #expect(first.store.computers.map(\.id) == second.store.computers.map(\.id))
    }

    @Test func confirmingOnlyTheAskingSideDoesNotStoreALink() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        try await first.desk.link(second.peer)
        first.desk.confirmOutgoing()
        await first.desk.poll()
        #expect(first.store.computers.isEmpty)
        #expect(second.store.computers.isEmpty)
        await first.desk.cancelOutgoing()
        #expect(second.desk.incoming == nil)
        #expect(first.desk.outgoing == nil)
    }

    @Test func refusingEndsTheRequestWithoutSaving() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        try await first.desk.link(second.peer)
        second.desk.refuseIncoming()
        await first.desk.poll()
        #expect(first.desk.outgoing?.progress == .refused)
        #expect(first.store.computers.isEmpty)
        #expect(second.store.computers.isEmpty)
    }

    @Test func aFalseCommitmentIsRefusedAndClearsTheRequest() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        bus.tamper = { request in
            guard request.path == ComputerDeskWire.show else { return request }
            let decoded = try? JSONDecoder().decode(ComputerDeskWire.Show.self, from: request.body)
            let show = ComputerDeskWire.Show(request: decoded?.request ?? "", key: decoded?.key ?? "",
                                             nonce: Data(repeating: 0, count: 32).base64EncodedString())
            return RemoteRequest(method: "POST", target: request.path,
                                 body: (try? JSONEncoder().encode(show)) ?? Data(), peerAddress: request.peerAddress)
        }
        await #expect(throws: (any Error).self) { try await first.desk.link(second.peer) }
        #expect(second.desk.incoming == nil)
        #expect(second.desk.received == nil)
        #expect(first.store.computers.isEmpty)
        #expect(second.store.computers.isEmpty)
    }
}
