import AletheChat
import AletheDesign
import SwiftUI

struct ChatMcpRowActions: View {
    let server: ChatMcpServer
    let working: String?
    let reconnect: (ChatMcpServer) -> Void
    let toggle: (ChatMcpServer) -> Void
    @Environment(\.metrics) private var metrics

    private var disabled: Bool { server.status == ChatMcpServer.disabled }

    var body: some View {
        HStack(spacing: metrics.space(.xs)) {
            if !disabled {
                Button { reconnect(server) } label: { WebIcon("arrow.triangle.2.circlepath").webProfileSized(13) }
                    .help(Text(verbatim: String(format: String(localized: "chat.mcp.reconnect"), server.name)))
                    .accessibilityLabel(Text(verbatim: String(format: String(localized: "chat.mcp.reconnect"),
                                                              server.name)))
            }
            Button { toggle(server) } label: { WebIcon(disabled ? "power" : "poweroff").webProfileSized(13) }
                .help(Text(verbatim: toggleLabel))
                .accessibilityLabel(Text(verbatim: toggleLabel))
        }
        .buttonStyle(ChatIconButtonStyle(width: 24, height: 24, radius: 5))
        .disabled(working != nil)
    }

    private var toggleLabel: String {
        let format = disabled ? String(localized: "chat.mcp.enable") : String(localized: "chat.mcp.disable")
        return String(format: format, server.name)
    }
}

struct ChatMcpAgents: View {
    let agents: [ChatCatalogAgent]
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        if !agents.isEmpty {
            HStack(spacing: metrics.space(.xs)) {
                Text("chat.tools.subagents").font(metrics.font(.caption).weight(.medium))
                Text(verbatim: "\(agents.count)").foregroundStyle(theme[.textTertiary])
            }
            .padding(.top, metrics.space(.xs))
            ForEach(agents, id: \.name) { agent in
                HStack(spacing: metrics.space(.s)) {
                    Text(verbatim: agent.name).foregroundStyle(theme[.textPrimary])
                    if let description = agent.description {
                        Text(verbatim: description).foregroundStyle(theme[.textTertiary]).lineLimit(1)
                    }
                }
                .font(metrics.font(.caption))
                .help(Text(verbatim: agent.description ?? ""))
            }
        }
    }
}
