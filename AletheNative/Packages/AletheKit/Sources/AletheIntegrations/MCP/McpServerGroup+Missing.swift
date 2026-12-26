import Foundation

extension McpServerGroup {
    static func missing(readable: Set<McpAgent>, present: Set<McpAgent>, records: [McpServerRecord]) -> [McpAgent] {
        let transport = records.first?.server.transport
        return McpAgent.allCases.filter { agent in
            readable.contains(agent) && !present.contains(agent) && !codexRejects(agent, transport)
        }
    }

    static func codexRejects(_ agent: McpAgent, _ transport: McpTransport?) -> Bool {
        guard agent == .codex, case .sse = transport else { return false }
        return true
    }
}
