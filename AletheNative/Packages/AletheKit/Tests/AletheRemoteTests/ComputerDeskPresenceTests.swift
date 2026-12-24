@testable import AletheRemote
import Foundation
import Testing

@Suite @MainActor struct ComputerDeskPresenceTests {
    @Test func discoveryRunsOnlyWithTheScreenAndAnnouncementsRepeatEveryFiveSeconds() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        await first.desk.setPresence(screen: .open, remote: .off, localAddress: first.address, mode: .lan)
        await second.desk.setPresence(screen: .closed, remote: .on, localAddress: second.address, mode: .lan)
        await bus.publish()
        #expect(first.desk.found == [second.peer])
        #expect(second.desk.found.isEmpty)
        first.desk.repeatAnnouncement()
        #expect(first.network.repeats == 0)
        first.advance(5)
        first.desk.repeatAnnouncement()
        #expect(first.network.repeats == 1)
        await first.desk.setPresence(screen: .closed, remote: .off, localAddress: first.address, mode: .lan)
        #expect(first.network.configuration == nil)
        #expect(first.desk.found.isEmpty)
        #expect(second.network.configuration != nil)
        second.desk.disable()
        #expect(second.network.configuration == nil)
    }

    @Test func tailscaleAndLoopbackNeverAnnounce() async {
        let bus = ComputerDeskBus()
        let machine = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        await machine.desk.enable()
        await machine.desk.setPresence(
            screen: .open, remote: .on, localAddress: machine.address, mode: .tailscale
        )
        #expect(machine.network.configuration == nil)
        await machine.desk.setPresence(screen: .open, remote: .on, localAddress: "127.0.0.1", mode: .lan)
        #expect(machine.network.configuration == nil)
        await machine.desk.setPresence(screen: .open, remote: .on, localAddress: "100.64.0.1", mode: .lan)
        #expect(machine.network.configuration == nil)
    }

    @Test func anAcceptedRequestKeepsTheListenerUntilItExpires() async throws {
        let bus = ComputerDeskBus()
        let first = ComputerDeskMachine("Laptop", address: "192.0.2.1", bus: bus)
        let second = ComputerDeskMachine("Desktop", address: "192.0.2.2", bus: bus)
        await first.desk.enable()
        await second.desk.enable()
        await second.desk.setPresence(screen: .open, remote: .off, localAddress: second.address, mode: .lan)
        try await first.desk.link(second.peer)
        await second.desk.acceptIncoming()
        await second.desk.setPresence(screen: .closed, remote: .off, localAddress: second.address, mode: .lan)
        #expect(second.network.configuration != nil)
        second.advance(120)
        await second.desk.settleNetwork()
        #expect(second.network.configuration == nil)
    }

    @Test func anIPAddressOrLocalhostUsesTheSystemName() {
        for name in ["192.0.2.1", "::1", "localhost", "LOCALHOST", "localhost.localdomain"] {
            #expect(ComputerIdentity.displayName(name, systemName: "System") == "System")
        }
        #expect(ComputerIdentity.displayName("Laptop", systemName: "System") == "Laptop")
        #expect(ComputerIdentity(name: "192.0.2.1").resolvingLocalName().name == "macOS")
    }
}
