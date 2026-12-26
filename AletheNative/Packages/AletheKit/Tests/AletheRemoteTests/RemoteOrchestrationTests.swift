@testable import AletheRemote
import Foundation
import Testing

final class FakeOrchestration: RemoteOrchestrationSource, @unchecked Sendable {
    var jobs: [RemoteBoardJob] = []
    var folders: [String] = []

    func boardJobs() async -> [RemoteBoardJob] { jobs }

    func sharedProjectFolders() async -> [String] { folders }
}

private let boardPeer = "192.168.1.52:51000"

private let boardJobs = [
    RemoteBoardJob(id: "1", agent: "codex", status: "running", cwd: "/work/shop/.alethe/worktrees/x",
                   spec: "Build the cart\nmore", needsApproval: true),
    RemoteBoardJob(id: "2", agent: "claude", status: "done", cwd: "/work/private", spec: "secret"),
    RemoteBoardJob(id: "3", agent: "claude", status: "queued", cwd: "/work/shopping", spec: "sibling folder"),
    RemoteBoardJob(id: "4", agent: "codex", status: "done", cwd: "/work/shop", spec: "old", isSuperseded: true),
]

private struct BoardHarness {
    let hub = RemoteHub(resolver: RemoteHostResolver(lanAddress: { "192.168.1.20" }, tailscaleAddress: { nil }))
    let workspace = FakeWorkspace()
    let orchestration = FakeOrchestration()
    let api: RemoteAPI

    init() {
        api = RemoteAPI(hub: hub, terminals: FakeTerminals(), workspace: workspace, assets: FakeAssets(),
                        orchestration: orchestration)
    }

    func pairDevice() async throws -> String {
        await hub.beginRun()
        await hub.openPairingWindow()
        let token = await hub.pairingToken
        let body = try JSONSerialization.data(withJSONObject: ["token": token, "deviceName": "Phone"])
        let response = await api.route(RemoteRequest(method: "POST", target: "/api/pair", headers: [:], body: body,
                                                     peerAddress: boardPeer))
        let object = try #require(try JSONSerialization.jsonObject(with: response.body) as? [String: Any])
        return try #require(object["sessionToken"] as? String)
    }

    func workers(token: String?) async throws -> (Int, RemoteOrchestration?) {
        let headers = token.map { ["Authorization": "Bearer \($0)"] } ?? [:]
        let response = await api.route(RemoteRequest(method: "GET", target: "/api/orchestration", headers: headers,
                                                     peerAddress: boardPeer))
        return (response.status, try? JSONDecoder().decode(RemoteOrchestration.self, from: response.body))
    }
}

struct RemoteOrchestrationTests {
    @Test func onlyWorkersInSharedProjectFoldersAreShown() {
        let board = RemoteOrchestration.forDevice(boardJobs, sharedFolders: ["/work/shop"])

        #expect(board.jobs.map(\.id) == ["1"])
        #expect(board.jobs.first?.task == "Build the cart")
        #expect(board.jobs.first?.needsApproval == true)
        #expect(board.jobs.first?.status == "running")
    }

    @Test func noSharedFolderShowsNoWorker() {
        #expect(RemoteOrchestration.forDevice(boardJobs, sharedFolders: []).jobs.isEmpty)
        #expect(RemoteOrchestration.forDevice(boardJobs, sharedFolders: ["", "  ", "/"]).jobs.isEmpty)
    }

    @Test func foldersCompareLikeWindows() {
        #expect(RemoteOrchestration.normalizedFolder(" C:\\Sites\\Shop\\ ") == "c:/sites/shop")
        #expect(RemoteOrchestration.isWithin("/Work/Shop/src", roots: ["/work/shop"]))
        #expect(RemoteOrchestration.isWithin("/work/shop", roots: ["/work/shop"]))
        #expect(!RemoteOrchestration.isWithin("/work/shopping", roots: ["/work/shop"]))
    }

    @Test func textIsClippedOnCharacters() {
        #expect(RemoteOrchestration.clip("ééé", to: 2) == "éé…")
        #expect(RemoteOrchestration.clip("ok", to: 5) == "ok")
        let long = RemoteBoardJob(id: "9", agent: "codex", status: "done", cwd: "/work/shop",
                                  spec: String(repeating: "a", count: 200), summary: String(repeating: "b", count: 700))
        let worker = RemoteOrchestration.forDevice([long], sharedFolders: ["/work/shop"]).jobs.first
        #expect(worker?.task.count == 161)
        #expect(worker?.summary.count == 601)
    }

    @Test func theRouteNeedsASessionAndFiltersTheBoard() async throws {
        let harness = BoardHarness()
        harness.orchestration.jobs = boardJobs
        harness.orchestration.folders = ["/work/shop"]
        #expect(try await harness.workers(token: nil).0 == 401)
        let token = try await harness.pairDevice()
        let (status, board) = try await harness.workers(token: token)
        #expect(status == 200)
        #expect(board?.jobs.map(\.id) == ["1"])
    }

    @Test func unsharingTheProjectHidesItsWorkers() async throws {
        let harness = BoardHarness()
        harness.orchestration.jobs = boardJobs
        let token = try await harness.pairDevice()
        #expect(try await harness.workers(token: token).1?.jobs.isEmpty == true)
    }

    @Test func startingAnAgentAsksTheDesktop() async throws {
        let harness = BoardHarness()
        let token = try await harness.pairDevice()
        let body = try JSONSerialization.data(withJSONObject: ["projectId": "p", "agent": "codex"])
        let response = await harness.api.route(RemoteRequest(
            method: "POST", target: "/api/open-agent", headers: ["Authorization": "Bearer \(token)"], body: body,
            peerAddress: boardPeer
        ))
        #expect(response.status == 204)
        var events = harness.hub.events.makeAsyncIterator()
        guard case .openAgent(let request) = await events.next() else {
            Issue.record("expected an open-agent event")
            return
        }
        #expect(request.projectID == "p")
        #expect(request.agent == "codex")
        #expect(request.deviceName == "Phone")
    }
}
