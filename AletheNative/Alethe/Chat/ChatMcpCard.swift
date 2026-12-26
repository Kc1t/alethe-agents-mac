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
            Image(systemName: "puzzlepiece.extension")
            Text("chat.tools.mcp").font(metrics.font(.footnote).weight(.medium))
            if catalog.catalog != nil || live != nil {
                Text(verbatim: "\(servers.count)").foregroundStyle(theme[.textTertiary])
            }
            Spacer(minLength: 0)
            if agent == .claude {
                Button(action: reload) { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless)
                    .disabled(catalog.loading)
                    .help(Text("chat.tools.refresh"))
                    .accessibilityLabel(Text("chat.tools.refresh"))
            }
            Button(action: onClose) { Image(systemName: "xmark") }
                .buttonStyle(.borderless)
                .help(Text("chat.close"))
                .accessibilityLabel(Text("chat.close"))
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
            Circle().fill(theme[Self.statusColors[server.status] ?? .statusIdle]).frame(width: 6, height: 6)
            Text(verbatim: server.name).foregroundStyle(theme[.textPrimary])
            if let scope = server.scope { Text(verbatim: scope).foregroundStyle(theme[.textTertiary]) }
            Text(Self.statusNames[server.status] ?? "chat.tools.mcpPending").foregroundStyle(theme[.textSecondary])
            Spacer(minLength: 0)
            if live != nil { ChatMcpRowActions(server: server, working: working, act: act) }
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

    private func act(_ server: ChatMcpServer, _ reconnect: Bool) {
        guard let session else { return }
        working = server.name
        let enable = server.status == ChatMcpServer.disabled
        Task {
            let reply: ChatControlReply
            if reconnect {
                reply = await session.reconnectMcp(server.name)
            } else {
                reply = await session.toggleMcp(server.name, enabled: enable)
            }
            failure = reply.failure
            working = nil
            await refresh()
        }
    }
}
