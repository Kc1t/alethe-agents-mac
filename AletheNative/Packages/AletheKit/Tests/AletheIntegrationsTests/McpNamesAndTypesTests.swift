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
    }

    @Test func codexIsNeverGivenAnSSEServer() {
        let server = McpServer(name: "linear", transport: .sse(url: "https://mcp.linear.app/sse", headers: [:]))
        #expect(server.unsupportedFields(for: .codex).map(\.field) == ["transport.sse"])
        #expect(server.unsupportedFields(for: .claude).isEmpty)
        let http = McpServer(name: "linear", transport: .http(url: "https://mcp.linear.app/mcp", headers: [:]))
        #expect(http.unsupportedFields(for: .codex).isEmpty)
    }
}
