import AletheIntegrations
import Foundation

enum McpBlockedText {
    static func text(_ blocked: [McpUnsupportedField]) -> String {
        guard !blocked.contains(where: { $0.field == "transport.sse" }) else {
            return String(localized: "mcp.sseCodexUnsupported")
        }
        return format("mcp.target.blocked", blocked.map(\.field).joined(separator: ", "))
    }
}
