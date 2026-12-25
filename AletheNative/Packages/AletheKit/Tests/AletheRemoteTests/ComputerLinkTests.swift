import AletheIntegrations
@testable import AletheRemote
import CryptoKit
import Foundation
import Synchronization
import Testing

final class Machine: Sendable {
    let folder = FileManager.default.temporaryDirectory.appending(path: "link-\(UUID().uuidString)")
    let store: LinkedComputerStore
    let host: ComputerLinkHost
    let hub: RemoteHub
    let api: ComputerLinkRouter
    let identity: ComputerIdentity
    let isAllowed = Mutex(true)
    let received = Mutex<[String]>([])
    let now = Mutex(Date())

    init(_ name: String) {
        store = LinkedComputerStore(folder: folder)
        identity = ComputerIdentity(name: name)
        hub = RemoteHub(resolver: RemoteHostResolver(lanAddress: { "127.0.0.1" }, tailscaleAddress: { nil }))
        let box = Box()
        host = ComputerLinkHost(store: store, identity: identity, handler: ComputerLinkHandler(
            isAllowed: { box.machine?.isAllowed.withLock { $0 } ?? false },
            call: { _, tool, arguments in
                box.machine?.received.withLock { $0.append(tool) }
                return ["echo": .object(arguments)]
            },
            changed: {}
        ), now: { box.machine?.now.withLock { $0 } ?? Date() })
        let phones = RemoteAPI(hub: hub, terminals: FakeTerminals(), workspace: FakeWorkspace(), assets: NoAssets())
        api = ComputerLinkRouter(hub: hub, computers: host, next: phones)
        box.machine = self
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    func open() async -> String {
        _ = await hub.start()
        await hub.setHTTPPort(9340)
        await hub.openPairingWindow()
        return await hub.pairingURL ?? ""
    }

    func client(
        to other: Machine, tamper: @escaping @Sendable (URLRequest) -> Data? = { _ in nil }
    ) -> ComputerLinkClient {
        ComputerLinkClient(store: store, identity: identity, ownURL: { "http://127.0.0.1:9350" }, transport: { request in
            await other.answer(request, body: tamper(request))
        })
    }

    func answer(_ request: URLRequest, body: Data? = nil) async -> (status: Int, body: Data) {
        let response = await api.route(RemoteRequest(
            method: "POST", target: request.url?.path ?? "", body: body ?? request.httpBody ?? Data(),
            peerAddress: "127.0.0.1:50000"
        ))
        return (response.status, response.body)
    }

    private final class Box: @unchecked Sendable { weak var machine: Machine? }
}

private struct NoAssets: RemoteAssetSource {
    func asset(at path: String, appIconTheme: String) async -> RemoteAsset? { nil }
}

func reason(_ body: () async throws -> Void) async -> String {
    do { try await body() } catch { return (error as? ComputerLinkError)?.message ?? "\(error)" }
    return "accepted"
}

@Suite struct ComputerLinkBoxTests {
    @Test func matchesTheVectorSharedWithTheOtherApps() throws {
        let box = ComputerLinkBox(secret: "test-secret", purpose: .call)
        let shared = "AQEBAQEBAQEBAQEBRovXL19AvqNOnWaH6H5M1qAze8ouleikk5UJ"
        #expect(box.open(shared, .request) == ["hello": 1])
        let nonce = try ChaChaPoly.Nonce(data: Data(repeating: 1, count: 12))
        #expect(try box.seal(Data(#"{"hello":1}"#.utf8), .request, nonce: nonce) == shared)
        #expect(box.open(shared, .reply) == nil)
        #expect(ComputerLinkBox(secret: "test-secret", purpose: .pair).open(shared, .request) == nil)
        #expect(ComputerLinkBox(secret: "other", purpose: .call).open(shared, .request) == nil)
    }
}

@Suite struct ComputerLinkTests {
    private let mac = Machine("Mac"), tower = Machine("Tower")

    private func callTower(_ computer: LinkedComputer, tool: String,
                           arguments: OrderedJSONObject = [:]) async throws -> OrderedJSON {
        try await mac.client(to: tower).call(computer, tool: tool, arguments: arguments)
    }

    private func linked() async throws -> LinkedComputer {
        try await mac.client(to: tower).link(await tower.open())
    }

    @Test func linkingLetsBothSidesCallEachOther() async throws {
        let computer = try await linked()
        #expect(computer.name == "Tower")
        #expect(tower.store.computers.map(\.name) == ["Mac"])
        #expect(tower.store.computers.first?.url == "http://127.0.0.1:9350")
        let there = try await callTower(computer, tool: "alethe_terminals", arguments: ["project": "x"])
        #expect(there == ["echo": ["project": "x"]])
        let back = try #require(tower.store.computers.first)
        _ = try await tower.client(to: mac).call(back, tool: "alethe_terminals")
        #expect(mac.received.withLock { $0 } == ["alethe_terminals"])
        #expect(await tower.hub.pairingRemaining == 0)
    }

    @Test func aLinkWorksOnceAndOnlyWithItsToken() async throws {
        let url = await tower.open()
        let because947 = await reason { _ = try await mac.client(to: tower).link(url.dropLast(4) + "aaaa") }
        #expect(because947.contains("Invalid"))
        _ = try await mac.client(to: tower).link(url)
        let because940 = await reason { _ = try await Machine("Other").client(to: tower).link(url) }
        #expect(because940.contains("closed"))
        let because874 = await reason { _ = try await tower.client(to: tower).link(await tower.open()) }
        #expect(because874.contains("same computer"))
        for text in ["", "hello", "https://127.0.0.1:1/?pair=a", "http://example.com:80/?pair=a", "http://127.0.0.1:1/"] {
            let because231 = await reason { _ = try await mac.client(to: tower).link(text) }
            #expect(because231.contains("not a link"))
        }
    }

    @Test func linkingAgainReplacesTheOldLink() async throws {
        let first = try await linked()
        let second = try await linked()
        #expect(first.id != second.id)
        #expect(mac.store.computers.count == 1)
        #expect(tower.store.computers.count == 1)
        let because470 = await reason { _ = try await callTower(first, tool: "alethe_terminals") }
        #expect(because470.contains("not linked"))
    }

    @Test func nothingRunsWhileTheSettingIsOff() async throws {
        let computer = try await linked()
        tower.isAllowed.withLock { $0 = false }
        let because837 = await reason { _ = try await callTower(computer, tool: "alethe_terminals") }
        #expect(because837.contains("turn it on there"))
        #expect(tower.received.withLock { $0.isEmpty })
        #expect(try await mac.client(to: tower).allowsControl(computer) == false)
        tower.isAllowed.withLock { $0 = true }
        #expect(try await mac.client(to: tower).allowsControl(computer) == true)
    }

    @Test func aRepeatedOrOldCallIsRefused() async throws {
        let computer = try await linked()
        let kept = Mutex<Data?>(nil)
        let recording = mac.client(to: tower) { request in
            kept.withLock { $0 = request.httpBody }
            return nil
        }
        _ = try await recording.call(computer, tool: "alethe_terminals")
        let again = mac.client(to: tower) { _ in kept.withLock { $0 } }
        let because426 = await reason { _ = try await again.call(computer, tool: "alethe_terminals") }
        #expect(because426.contains("different call"))
        #expect(tower.received.withLock { $0.count } == 1)
        tower.now.withLock { $0 = Date().addingTimeInterval(200) }
        let because431 = await reason { _ = try await callTower(computer, tool: "alethe_terminals") }
        #expect(because431.contains("clocks"))
    }

    @Test func aCallSentBackToItsAuthorIsRefused() async throws {
        let computer = try await linked()
        let toItself = mac.client(to: mac)
        let because167 = await reason { _ = try await toItself.call(computer, tool: "alethe_terminals") }
        #expect(because167.contains("did not come from"))
        #expect(mac.received.withLock { $0.isEmpty })
    }

    @Test func removingEndsTheLinkOnBothSides() async throws {
        let computer = try await linked()
        await mac.client(to: tower).remove(computer)
        #expect(mac.store.computers.isEmpty)
        #expect(tower.store.computers.isEmpty)
    }

    @Test func aPhoneSessionCannotReachTheTools() async throws {
        _ = await tower.open()
        let body = Data(#"{"id":"none","box":"AAAA"}"#.utf8)
        let response = await tower.api.route(RemoteRequest(method: "POST", target: "/api/computers/call", body: body,
                                                           peerAddress: "10.0.0.9:1"))
        #expect(response.status == 401)
        #expect(tower.received.withLock { $0.isEmpty })
    }

    @Test func theFileSurvivesAndIsPrivate() async throws {
        let computer = try await linked()
        let file = mac.folder.appending(path: LinkedComputerStore.fileName)
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
        let reopened = LinkedComputerStore(folder: mac.folder)
        #expect(reopened.computers.map(\.id) == [computer.id])
        #expect(reopened.machineID == mac.store.machineID)
    }

    @Test func theAddressIsOnlyTakenFromTheComputerItself() {
        #expect(ComputerLinkHost.address("http://10.0.0.2:9340", from: "10.0.0.2:51000") == "http://10.0.0.2:9340")
        #expect(ComputerLinkHost.address("http://10.0.0.3:9340", from: "10.0.0.2:51000") == nil)
        #expect(ComputerLinkHost.address("https://10.0.0.2:9340", from: "10.0.0.2:51000") == nil)
    }

    @Test func aLinkedComputerKeepsRemoteControlOn() async {
        let clock = Mutex(Date())
        let hub = RemoteHub(now: { clock.withLock { $0 } })
        clock.withLock { $0 = $0.addingTimeInterval(RemoteLimits.idleDisable + 60) }
        #expect(await hub.isIdle())
        await hub.setHasLinkedComputers(true)
        #expect(await !hub.isIdle())
    }
}
