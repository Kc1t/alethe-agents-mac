@testable import AletheRemote
import Foundation
import Testing

@Suite(.timeLimit(.minutes(1))) struct RemoteOutboxTests {
    private let capacity = 256

    private func pairedHub() async throws -> (hub: RemoteHub, device: Int) {
        let hub = RemoteHub(resolver: RemoteHostResolver(lanAddress: { "192.168.1.20" }, tailscaleAddress: { nil }))
        await hub.beginRun()
        await hub.openPairingWindow()
        let pairing = try await hub.pair(token: await hub.pairingToken, name: "Phone", address: "127.0.0.1:1")
        return (hub, pairing.deviceID)
    }

    @Test func aDeviceThatStopsReadingIsDroppedInsteadOfQueuingForever() async throws {
        let (hub, device) = try await pairedHub()
        let stream = try #require(await hub.attach(device))
        await hub.setSubscription(device, terminalID: "tab-1")
        var delivered = 0
        for index in 0..<(capacity + 50) {
            delivered += await hub.publish(terminalID: "tab-1", payload: { "frame \(index)" })
        }
        try #require(delivered == capacity)
        let built = Flag()
        #expect(await hub.publish(terminalID: "tab-1", payload: { built.set(); return "late" }) == 0)
        #expect(!built.isSet)
        var received = 0
        for await _ in stream { received += 1 }
        #expect(received == capacity)
        #expect(await hub.sessionAlive(device))
    }

    @Test func aDeviceThatKeepsUpGetsEverything() async throws {
        let (hub, device) = try await pairedHub()
        let stream = try #require(await hub.attach(device))
        await hub.setSubscription(device, terminalID: "tab-1")
        var iterator = stream.makeAsyncIterator()
        for index in 0..<(capacity * 2) {
            #expect(await hub.publish(terminalID: "tab-1", payload: { "frame \(index)" }) == 1)
            #expect(await iterator.next() == "frame \(index)")
        }
    }
}
