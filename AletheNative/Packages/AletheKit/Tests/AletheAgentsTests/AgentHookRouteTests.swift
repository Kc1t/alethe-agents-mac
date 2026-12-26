@testable import AletheAgents
import Foundation
import Synchronization
import Testing

@Suite struct AgentHookRouteTests {
    private func request(_ path: String) -> HTTPRequest {
        HTTPRequest(method: "POST", path: path, headers: ["x-alethe-token": "secret", "x-alethe-tab": "tab1"],
                    body: Data("{}".utf8))
    }

    private func status(_ route: AgentHookServer.Route) -> Int? {
        if case .status(let code) = route { return code }
        return nil
    }

    @Test func onlyTheKnownHookRoutesReachTheHandler() {
        let received = Mutex<[String]>([])
        let server = AgentHookServer(token: "secret") { agent, _, _ in received.withLock { $0.append(agent) } }
        #expect(status(server.route(request("/hook/claude"))) == 200)
        #expect(status(server.route(request("/hook/codex"))) == 200)
        #expect(status(server.route(request("/hook/\(AgentHookWiring.codexSubagentRoute)"))) == 200)
        #expect(status(server.route(request("/hook/unknown"))) == 404)
        #expect(status(server.route(request("/hook/"))) == 404)
        #expect(status(server.route(request("/hook/claude/extra"))) == 404)
        #expect(status(server.route(request("/hookclaude"))) == 404)
        #expect(received.withLock { $0 } == ["claude", "codex", AgentHookWiring.codexSubagentRoute])
    }

    @Test func aQueryStringDoesNotChangeTheRoute() {
        let received = Mutex<[String]>([])
        let server = AgentHookServer(token: "secret") { agent, _, _ in received.withLock { $0.append(agent) } }
        #expect(status(server.route(request("/hook/claude?source=test"))) == 200)
        #expect(received.withLock { $0 } == ["claude"])
    }
}
