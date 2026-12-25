@testable import AletheRemote
import Foundation
import Synchronization
import Testing

@Suite struct RemoteAddressTests {
    private final class Network: Sendable {
        let address = Mutex("127.0.0.1")
        let own = Mutex<Set<String>>([])

        var resolver: RemoteHostResolver {
            RemoteHostResolver(lanAddress: { self.address.withLock { $0 } }, tailscaleAddress: { nil },
                               isOwn: { host in self.own.withLock { $0.contains(host) } })
        }

        func join(_ next: String) {
            address.withLock { $0 = next }
            own.withLock { $0 = [next] }
        }
    }

    private let network = Network()

    @Test func anAddressThatCameAfterTheStartIsFollowed() async {
        let hub = RemoteHub(resolver: network.resolver)
        #expect(await !hub.hasMoved(), "it is off")
        _ = await hub.start()
        #expect(await !hub.hasMoved(), "there is no network yet")
        network.join("10.0.0.5")
        #expect(await hub.hasMoved())
    }

    @Test func anAddressIsKeptWhileItIsStillThisComputers() async {
        network.join("10.0.0.5")
        let hub = RemoteHub(resolver: network.resolver)
        _ = await hub.start()
        network.address.withLock { $0 = "192.168.0.9" }
        network.own.withLock { $0 = ["10.0.0.5", "192.168.0.9"] }
        #expect(await !hub.hasMoved())
        network.join("127.0.0.1")
        #expect(await !hub.hasMoved(), "the network is down")
        network.join("192.168.0.9")
        #expect(await hub.hasMoved())
    }

    @Test func theListenersStartAgainOnTheNewAddress() async {
        let service = RemoteControlService(
            hub: RemoteHub(resolver: network.resolver), terminals: FakeTerminals(), workspace: FakeWorkspace(),
            assets: FakeAssets(),
            configuration: .init(httpPorts: 9430...9440, webSocketPorts: 9431...9441, idleCheckInterval: .seconds(3600))
        )
        await service.setEnabled(true)
        let generation = await service.hub.generation
        await service.followAddress()
        #expect(await service.hub.generation == generation)
        network.join("::1")
        let info = await service.followAddress()
        #expect(info.enabled)
        #expect(await service.hub.host == "::1")
        #expect(await service.hub.generation > generation)
        network.join("127.0.0.1")
        #expect(await service.openPairing().pairingURL?.contains("::1") == true, "it is kept while offline")
        await service.stop()
    }

    @Test func onlyAnAddressOfThisComputerIsItsOwn() {
        #expect(RemoteHost.isOwnAddress("127.0.0.1"))
        #expect(!RemoteHost.isOwnAddress("203.0.113.7"))
        #expect(!RemoteHost.isOwnAddress(""))
    }

    @MainActor
    @Test func aFailedStartIsTriedAgainWithLongerPauses() async throws {
        let pauses = Mutex<[Duration]>([])
        let retries = RemoteStartRetries { pause in pauses.withLock { $0.append(pause) } }
        var starts = 0
        for count in 1...5 {
            retries.schedule { starts += 1 }
            for _ in 0..<100 where starts < count { try await Task.sleep(for: .milliseconds(2)) }
        }
        #expect(starts == 5)
        #expect(pauses.withLock { $0 } == [.seconds(5), .seconds(15), .seconds(60), .seconds(300), .seconds(300)])
        #expect(retries.isTrying)
        retries.schedule { starts += 1 }
        retries.stop()
        try await Task.sleep(for: .milliseconds(20))
        #expect(starts == 5)
        #expect(!retries.isTrying)
    }
}
