import AletheChat
import AletheDesign
import SwiftUI

struct ChatMcpCard: View {
    private static let statusNames: [String: LocalizedStringKey] = [
        ChatMcpServer.connected: "chat.tools.mcpConnected", ChatMcpServer.failed: "chat.tools.mcpFailed",
        ChatMcpServer.needsAuth: "chat.tools.mcpNeedsAuth", ChatMcpServer.pending: "chat.tools.mcpPending",
        ChatMcpServer.disabled: "chat.tools.mcpDisabled",
    ]
    private static let statusColors: [String: ThemeToken] = [
        ChatMcpServer.connected: .statusActive, ChatMcpServer.failed: .statusStopped,
        ChatMcpServer.needsAuth: .statusWaiting, ChatMcpServer.disabled: .statusDisabled,
    ]

    let agent: ChatAgent
    let session: ChatSession?
    let catalog: ChatCatalogs.Entry
    let onReload: () -> Void
    let onClose: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var live: [ChatMcpServer]?
    @State private var working: String?
    @State private var failure: String?

    private var servers: [ChatMcpServer] { live ?? catalog.catalog?.mcpServers ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(.s)) {
            header
            content
        }
        .padding(metrics.space(.m))
        .background(theme[.bgElevated], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
        .overlay(RoundedRectangle(cornerRadius: metrics.radius(.md)).strokeBorder(theme[.border]))
        .task(id: session.map { ObjectIdentifier($0) }) { await refresh() }
        .accessibilityIdentifier("chat.mcp")
    }

    private var header: some View {
        HStack(spacing: metrics.space(.s)) {
            WebIcon("puzzlepiece.extension").webProfileSized(13)
            Text("chat.tools.mcp").font(metrics.font(.footnote).weight(.medium))
            if catalog.catalog != nil || live != nil {
                Text(verbatim: "\(servers.count)").foregroundStyle(theme[.textTertiary])
            }
            Spacer(minLength: 0)
            if agent == .claude {
                Button(action: reload) { WebIcon("arrow.clockwise").webProfileSized(13) }
                    .buttonStyle(ChatIconButtonStyle(width: 24, height: 24, radius: 5))
                    .disabled(catalog.loading)
                    .help(Text("chat.tools.refresh"))
                    .accessibilityLabel(Text("chat.tools.refresh"))
            }
            Button(action: onClose) { WebIcon("xmark").webProfileSized(13) }
                .buttonStyle(ChatIconButtonStyle(width: 24, height: 24, radius: 5))
                .help(Text("chat.tools.close"))
                .accessibilityLabel(Text("chat.tools.close"))
        }
        .font(metrics.font(.caption))
        .foregroundStyle(theme[.textPrimary])
    }

    @ViewBuilder
    private var content: some View {
        if agent == .codex {
            note("chat.mcp.codexNote")
        } else if catalog.failed, live == nil {
            note("chat.tools.failed")
        } else if catalog.catalog == nil, live == nil {
            note("chat.tools.loading")
        } else {
            if servers.isEmpty { note("chat.tools.noMcp") }
            if live == nil { note("chat.mcp.liveHint") }
            if let failure, !failure.isEmpty { Text(verbatim: failure).foregroundStyle(theme[.statusStopped]) }
            ForEach(servers) { server in row(server) }
            ChatMcpAgents(agents: catalog.catalog?.agents ?? [])
        }
    }

    private func row(_ server: ChatMcpServer) -> some View {
        HStack(spacing: metrics.space(.s)) {
            Circle().fill(theme[Self.statusColors[server.status] ?? .statusIdle])
                .frame(width: metrics.space(.s), height: metrics.space(.s))
            Text(verbatim: server.name).foregroundStyle(theme[.textPrimary])
            if let scope = server.scope { Text(verbatim: scope).foregroundStyle(theme[.textTertiary]) }
            Text(Self.statusNames[server.status] ?? "chat.tools.mcpPending").foregroundStyle(theme[.textSecondary])
            Spacer(minLength: 0)
            if live != nil {
                ChatMcpRowActions(server: server, working: working, reconnect: reconnect, toggle: toggle)
            }
        }
        .font(metrics.font(.caption))
        .help(server.error.map { Text(verbatim: $0) } ?? Text(verbatim: ""))
    }

    private func note(_ key: LocalizedStringKey) -> some View {
        Text(key)
            .font(metrics.font(.caption))
            .foregroundStyle(theme[.textTertiary])
            .fixedSize(horizontal: false, vertical: true)
    }

    private func reload() {
        onReload()
        Task { await refresh() }
    }

    private func refresh() async {
        guard agent == .claude, let session else { return }
        live = await session.mcpStatus()
    }

    private func reconnect(_ server: ChatMcpServer) {
        perform(server) { await $0.reconnectMcp(server.name) }
    }

    private func toggle(_ server: ChatMcpServer) {
        let enable = server.status == ChatMcpServer.disabled
        perform(server) { await $0.toggleMcp(server.name, enabled: enable) }
    }

    private func perform(_ server: ChatMcpServer, _ request: @escaping (ChatSession) async -> ChatControlReply) {
        guard let session else { return }
        working = server.name
        Task {
            let reply = await request(session)
            failure = reply.failure
            working = nil
            await refresh()
        }
    }
}
