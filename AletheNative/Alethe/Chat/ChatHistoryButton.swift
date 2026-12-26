import AletheChat
import AletheDesign
import AletheModel
import SwiftUI

struct ChatHistoryButton: View {
    let paneID: PaneID
    let current: String
    let projectId: String?
    let onOpen: (String) -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var open = false

    var body: some View {
        Button { open.toggle() } label: { Image(systemName: "clock.arrow.circlepath") }
            .buttonStyle(.borderless)
            .help(Text("chat.history.title"))
            .accessibilityLabel(Text("chat.history.title"))
            .accessibilityIdentifier("chat.history")
            .popover(isPresented: $open, arrowEdge: .bottom) {
                ChatHistoryList(paneID: paneID, current: current, projectId: projectId) { picked in
                    open = false
                    onOpen(picked)
                }
                .environment(environment)
                .environment(\.theme, theme)
                .environment(\.metrics, metrics)
            }
    }
}

private struct ChatHistoryList: View {
    let paneID: PaneID
    let current: String
    let projectId: String?
    let onPick: (String) -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var query = ""
    @FocusState private var searching: Bool

    private var items: [ChatConversation] {
        environment.contentPanes.chats.history(for: paneID, projectId: projectId, query: query)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(.s)) {
            TextField("chat.history.search", text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($searching)
            Button { onPick(ChatIdentifier.make()) } label: {
                Label("chat.history.new", systemImage: "plus")
            }
            .buttonStyle(.borderless)
            Divider()
            list
        }
        .padding(metrics.space(.m))
        .frame(width: metrics.size(280))
        .onAppear { searching = true }
    }

    @ViewBuilder private var list: some View {
        let shown = items
        if shown.isEmpty {
            Text(query.isEmpty ? LocalizedStringKey("chat.history.empty") : "chat.history.noMatch")
                .font(metrics.font(.caption))
                .foregroundStyle(theme[.textTertiary])
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: metrics.space(.xxs)) {
                    ForEach(shown) { conversation in row(conversation) }
                }
            }
            .frame(maxHeight: metrics.size(320))
        }
    }

    private func row(_ conversation: ChatConversation) -> some View {
        Button { onPick(conversation.id) } label: {
            HStack(spacing: metrics.space(.s)) {
                AgentLogo(agent: conversation.agent.rawValue, size: 13)
                Text(verbatim: conversation.title.isEmpty ? conversation.id : conversation.title)
                    .lineLimit(1)
                    .foregroundStyle(theme[conversation.id == current ? .textPrimary : .textSecondary])
                    .fontWeight(conversation.id == current ? .medium : .regular)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(Text(verbatim: conversation.title))
    }
}
