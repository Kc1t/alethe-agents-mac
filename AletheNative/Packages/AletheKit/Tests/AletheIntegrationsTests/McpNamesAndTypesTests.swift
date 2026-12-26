@testable import AletheIntegrations
import Foundation
import Testing

@Suite struct McpNamesAndTypesTests {
    @Test func claudeNamesMayHoldColonsAndTheStatusComesFromTheMarker() {
        let stdout = """
        Checking MCP server health…

        plugin:figma:figma: https://mcp.figma.com/mcp (HTTP) - ✔ Connected
        plugin:github:github: npx -y @github/mcp - ✘ Failed to connect
        linear: https://mcp.linear.app/sse (SSE) - ⚠ Needs authentication
        authy: node /opt/auth/server.js --auth - ✓ Connected
        legacy: node old.js - disconnected
        words: node w.js - Needs authentication
        """
        let health = McpHealthParser.parseClaude(stdout)
        #expect(health.map(\.name) == ["plugin:figma:figma", "plugin:github:github", "linear", "authy", "legacy",
                                       "words"])
        #expect(health.map(\.status) == [.connected, .failed, .needsAuth, .connected, .failed, .needsAuth])
    }

    @Test func aTargetWithADashKeepsTheLastSplit() {
        let health = McpHealthParser.parseClaude("my-server: npx -y some-pkg - ok - ✔ Connected\n")
        #expect(health == [McpHealth(name: "my-server", status: .connected)])
        let styled = McpHealthParser.parseClaude("linear: https://mcp.linear.app/sse (SSE) - ⚠\u{FE0F} Needs login\n")
        #expect(styled == [McpHealth(name: "linear", status: .needsAuth)])
    }

    @Test func codexIsNeverGivenAnSSEServer() {
        let server = McpServer(name: "linear", transport: .sse(url: "https://mcp.linear.app/sse", headers: [:]))
        #expect(server.unsupportedFields(for: .codex).map(\.field) == ["transport.sse"])
        #expect(server.unsupportedFields(for: .claude).isEmpty)
        let http = McpServer(name: "linear", transport: .http(url: "https://mcp.linear.app/mcp", headers: [:]))
        #expect(http.unsupportedFields(for: .codex).isEmpty)
    }

    @Test func codexIsNotCountedAsMissingAnSSEServer() {
        let source = McpSourceState(kind: .user, url: URL(filePath: "/tmp/mcp.json"), exists: true, writable: true)
        let sse = McpServer(name: "linear", transport: .sse(url: "https://mcp.linear.app/sse", headers: [:]))
        let http = McpServer(name: "notion", transport: .http(url: "https://mcp.notion.com/mcp", headers: [:]))
        let records = [sse, http].map { server in
            McpServerRecord(server: server, agent: .claude, scope: .global, sourceKind: .user, sourceURL: source.url)
        }
        let groups = McpStore.groups([
            McpAgentSnapshot(agent: .claude, scope: .global, sources: [source], servers: records),
            McpAgentSnapshot(agent: .codex, scope: .global, sources: [source]),
        ])
        #expect(groups.map(\.name) == ["linear", "notion"])
        #expect(groups.map(\.missingAgents) == [[], [.codex]])
    }

    @Test func theHealthCheckRunsInTheProjectFolder() async throws {
        let folders = FolderLog()
        let checker = McpHealthChecker(resolve: { $0 }, run: { _, _, folder, _ in
            folders.append(folder)
            return ExternalCommandResult(status: 0, stdout: "", stderr: "")
        })
        let project = URL(filePath: "/tmp/alethe-project", directoryHint: .isDirectory)
        _ = try await checker.check(.claude, in: project)
        _ = try await checker.check(.codex)
        #expect(folders.all == [project, nil])
    }
}

private final class FolderLog: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [URL?] = []
    func append(_ folder: URL?) { lock.withLock { items.append(folder) } }
    var all: [URL?] { lock.withLock { items } }
}
