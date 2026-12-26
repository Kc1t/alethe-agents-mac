@testable import AletheRemote
import Foundation
import Testing

private let agentPeer = "192.168.1.51:51000"

private struct AgentRouteHarness {
    let clock = TestClock()
    let hub: RemoteHub
    let terminals = FakeTerminals()
    let workspace = FakeWorkspace()
    let api: RemoteAPI

    init() {
        let clock = clock
        let resolver = RemoteHostResolver(lanAddress: { "192.168.1.20" }, tailscaleAddress: { nil })
        hub = RemoteHub(resolver: resolver, now: { clock.now })
        workspace.tabs.append(RemoteSharedTab(terminalID: "codex-1", agent: "codex", cwd: "/tmp/p", sessionID: nil))
        api = RemoteAPI(hub: hub, terminals: terminals, workspace: workspace, assets: FakeAssets())
    }

    func pairDevice() async throws -> String {
        await hub.beginRun()
        await hub.openPairingWindow()
        let token = await hub.pairingToken
        let response = await api.route(post("/api/pair", ["token": token, "deviceName": "Phone"], token: nil))
        #expect(response.status == 200)
        let object = try #require(try JSONSerialization.jsonObject(with: response.body) as? [String: Any])
        return try #require(object["sessionToken"] as? String)
    }

    func get(_ target: String, token: String?) -> RemoteRequest {
        RemoteRequest(method: "GET", target: target, headers: headers(token), peerAddress: agentPeer)
    }

    func post(_ target: String, _ body: [String: Any], token: String?) -> RemoteRequest {
        RemoteRequest(method: "POST", target: target, headers: headers(token),
                      body: (try? JSONSerialization.data(withJSONObject: body)) ?? Data(), peerAddress: agentPeer)
    }

    func openAgent(_ project: String, _ agent: String, token: String?) async -> Int {
        await api.route(post("/api/open-agent", ["projectId": project, "agent": agent], token: token)).status
    }

    func control(_ terminal: String, _ action: String, token: String) async -> Int {
        await api.route(post("/api/agent-control", ["ptyId": terminal, "action": action], token: token)).status
    }

    private func headers(_ token: String?) -> [String: String] {
        token.map { ["Authorization": "Bearer \($0)"] } ?? [:]
    }
}

struct RemoteAgentRouteTests {
    @Test func workersNeedASessionAndAreEmptyWithoutAnOrchestrator() async throws {
        let harness = AgentRouteHarness()
        #expect(await harness.api.route(harness.get("/api/orchestration", token: nil)).status == 401)
        let token = try await harness.pairDevice()
        let response = await harness.api.route(harness.get("/api/orchestration", token: token))
        #expect(response.status == 200)
        let object = try #require(try JSONSerialization.jsonObject(with: response.body) as? [String: Any])
        let jobs = try #require(object["jobs"] as? [Any])
        #expect(jobs.isEmpty)
    }

    @Test func claudeAndCodexStartInAKnownProject() async throws {
        let harness = AgentRouteHarness()
        let token = try await harness.pairDevice()
        #expect(await harness.openAgent("p", "codex", token: token) == 204)
        #expect(await harness.openAgent("p", "claude", token: token) == 204)
        #expect(harness.terminals.writes.isEmpty)
    }

    @Test func otherAgentsAreNotStarted() async throws {
        let harness = AgentRouteHarness()
        let token = try await harness.pairDevice()
        for agent in ["shell", "opencode", "", "Claude"] {
            #expect(await harness.openAgent("p", agent, token: token) == 400, "\(agent)")
        }
    }

    @Test func anUnknownProjectIs404() async throws {
        let harness = AgentRouteHarness()
        let token = try await harness.pairDevice()
        #expect(await harness.openAgent("gone", "claude", token: token) == 404)
        #expect(await harness.openAgent("Project", "claude", token: token) == 404)
    }

    @Test func startingAnAgentNeedsAValidSession() async throws {
        let harness = AgentRouteHarness()
        #expect(await harness.openAgent("p", "claude", token: nil) == 401)
        #expect(await harness.openAgent("p", "claude", token: "not-a-session") == 401)
        let token = try await harness.pairDevice()
        await harness.hub.revokeAll()
        #expect(await harness.openAgent("p", "claude", token: token) == 401)
    }

    @Test func readOnlyRefusesStartingAnAgent() async throws {
        let harness = AgentRouteHarness()
        let token = try await harness.pairDevice()
        await harness.hub.setReadOnly(true)
        #expect(await harness.openAgent("p", "claude", token: token) == 403)
        #expect(await harness.control("claude-1", "send_now", token: token) == 403)
        #expect(harness.terminals.writes.isEmpty)
    }

    @Test func startingAgentsCountsAgainstTheMessageRate() async throws {
        let harness = AgentRouteHarness()
        let token = try await harness.pairDevice()
        for _ in 0..<RemoteLimits.messageRateLimit {
            #expect(await harness.openAgent("p", "claude", token: token) == 204)
        }
        #expect(await harness.openAgent("p", "claude", token: token) == 429)
    }

    @Test func aMalformedStartIs400() async throws {
        let harness = AgentRouteHarness()
        let token = try await harness.pairDevice()
        var request = harness.post("/api/open-agent", [:], token: token)
        request.body = Data("not json".utf8)
        #expect(await harness.api.route(request).status == 400)
        let missing = harness.post("/api/open-agent", ["agent": "claude"], token: token)
        #expect(await harness.api.route(missing).status == 400)
    }

    @Test func sendNowTypesClaudesChordAsTwoKeys() async throws {
        let harness = AgentRouteHarness()
        let token = try await harness.pairDevice()
        #expect(await harness.control("claude-1", "send_now", token: token) == 204)
        #expect(harness.terminals.writes.map(\.0) == ["claude-1", "claude-1"])
        #expect(harness.terminals.writes.map(\.1) == ["\u{18}", "\u{13}"])
    }

    @Test func sendNowIsForSharedClaudeTerminalsOnly() async throws {
        let harness = AgentRouteHarness()
        let token = try await harness.pairDevice()
        #expect(await harness.control("codex-1", "send_now", token: token) == 400)
        #expect(await harness.control("open-1", "send_now", token: token) == 409)
        #expect(await harness.control("shell-1", "send_now", token: token) == 409)
        #expect(await harness.control("private", "send_now", token: token) == 403)
        #expect(harness.terminals.writes.isEmpty)
    }
}
