import AletheChat
import AletheDesign
import AletheModel
import SwiftUI

struct ChatHistoryButton: View {
    let paneID: PaneID
    let current: String
    let projectId: String?
    let request: Int
    let onNew: () -> Void
    let onOpen: (String) -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var open = false

    @State private var frame = CGRect.zero

    var body: some View {
        if metrics.isWebInterface { webButton } else { nativeButton }
    }

    private var webButton: some View {
        button(present)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            .onChange(of: request) { present() }
    }

    private func present() {
        let host = WebMenuHost.shared
        host.present(anchor: frame, trailing: true, content: AnyView(list { picked in
            host.dismiss()
            pick(picked)
        }))
        host.presentation?.capturesKeyboard = false
    }

    private func pick(_ conversation: String?) {
        if let conversation { onOpen(conversation) } else { onNew() }
    }

    private var nativeButton: some View {
        button { open.toggle() }
            .onChange(of: request) { open = true }
            .popover(isPresented: $open, arrowEdge: .bottom) {
                list { picked in
                    open = false
                    pick(picked)
                }
                .padding(metrics.size(4))
                .environment(environment)
                .environment(\.theme, theme)
                .environment(\.metrics, metrics)
            }
    }

    private func button(_ action: @escaping () -> Void) -> some View {
        Button(action: action) { WebIcon("clock.arrow.circlepath").webProfileSized(14) }
            .buttonStyle(ChatIconButtonStyle())
            .help(Text("chat.history.title"))
            .accessibilityLabel(Text("chat.history.title"))
            .accessibilityIdentifier("chat.history")
    }

    private func list(_ onPick: @escaping (String?) -> Void) -> some View {
        ChatHistoryList(paneID: paneID, current: current, projectId: projectId, onPick: onPick)
    }
}

private struct ChatHistoryList: View {
    let paneID: PaneID
    let current: String
    let projectId: String?
    let onPick: (String?) -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var query = ""
    @FocusState private var searching: Bool

    private var items: [ChatConversation] {
        environment.contentPanes.chats.history(for: paneID, projectId: projectId, query: query)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(2)) {
            HStack(spacing: metrics.size(6)) {
                WebIcon("magnifyingglass").webProfileSized(12).foregroundStyle(theme[.fgFaint])
                TextField("chat.history.search", text: $query)
                    .textFieldStyle(.plain)
                    .font(metrics.font(size: 12))
                    .foregroundStyle(theme[.fg])
                    .focused($searching)
            }
            .padding(.horizontal, metrics.size(8))
            .frame(height: metrics.size(28))
            theme[.borderSubtle].frame(height: metrics.size(1))
            ChatHistoryRow(current: false) { onPick(nil) } label: {
                WebIcon("plus").webProfileSized(13)
                Text("chat.history.new")
            }
            list
        }
        .frame(width: metrics.size(272))
        .onAppear { searching = true }
    }

    @ViewBuilder private var list: some View {
        let shown = items
        if shown.isEmpty {
            Text(query.isEmpty ? LocalizedStringKey("chat.history.empty") : "chat.history.noMatch")
                .font(metrics.font(size: 12))
                .foregroundStyle(theme[.fgFaint])
                .padding(.horizontal, metrics.size(8))
                .padding(.vertical, metrics.size(10))
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(shown) { conversation in
                        ChatHistoryRow(current: conversation.id == current) { onPick(conversation.id) } label: {
                            AgentLogo(agent: conversation.agent.rawValue, size: 13)
                            Text(verbatim: conversation.title.isEmpty
                                ? String(localized: "chat.untitled") : conversation.title)
                        }
                        .help(Text(verbatim: conversation.title))
                    }
                }
            }
            .webScrollStyle()
            .frame(height: metrics.size(min(CGFloat(shown.count) * 28, 280)))
        }
    }
}

private struct ChatHistoryRow<Content: View>: View {
    let current: Bool
    let action: () -> Void
    @ViewBuilder let label: () -> Content
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: metrics.size(8)) {
                label()
                Spacer(minLength: 0)
            }
            .font(metrics.font(size: 12))
            .foregroundStyle(theme[hovering || current ? .fg : .fgMuted])
            .lineLimit(1)
            .padding(.horizontal, metrics.size(8))
            .frame(height: metrics.size(28))
            .background(theme[.panelHover].opacity(hovering ? 1 : 0),
                        in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
