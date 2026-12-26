import AletheChat
import AletheDesign
import AletheModel
import SwiftUI

struct ChatPaneMenus: View {
    let conversation: ChatConversation?
    let busy: Bool
    let paneID: PaneID
    let projectId: String?
    let onOpen: (String) -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics

    var body: some View {
        HStack(spacing: metrics.space(.xs)) {
            ChatHistoryButton(paneID: paneID, current: conversation?.id ?? "",
                              projectId: projectId ?? conversation?.projectId, onOpen: onOpen)
            if let conversation {
                WebMenu(content: { items(conversation) }, label: {
                    Image(systemName: "ellipsis")
                }, trailing: true)
                .fixedSize()
                .help(Text("chat.more.title"))
                .accessibilityLabel(Text("chat.more.title"))
                .accessibilityIdentifier("chat.more")
            }
        }
    }

    @ViewBuilder private func items(_ conversation: ChatConversation) -> some View {
        let hasMessages = !conversation.messages.isEmpty
        let other = ChatConversationMoves.otherAgent(than: conversation.agent)
        if hasMessages && !busy {
            Button(String(format: String(localized: "chat.more.continueIn"), other == .codex ? "Codex" : "Claude")) {
                ChatTerminalActions.continueIn(other, from: conversation, pane: paneID, environment: environment)
            }
        }
        if ChatTerminalSwitch.canOpenInTerminal(conversation, busy: busy) {
            Button("chat.more.openInTerminal") {
                ChatTerminalActions.openInTerminal(conversation, environment: environment)
            }
            .accessibilityIdentifier("chat.openInTerminal")
        }
        if hasMessages {
            Button("chat.more.export") { ChatTerminalActions.export(conversation) }
        }
        Button("chat.more.rename") { rename(conversation) }
    }

    private func rename(_ conversation: ChatConversation) {
        let session = environment.contentPanes.chats.session(conversation.id)
        SidebarRenamePrompt.name(initial: conversation.title, width: metrics.size(280),
                                 height: metrics.size(24)) { name in
            Task { await session?.rename(name) }
        }
    }
}

struct ChatTerminalBanner: View {
    let conversation: ChatConversation
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    private var held: Bool { ChatTerminalActions.holdsSession(conversation, environment: environment) }

    var body: some View {
        HStack(spacing: metrics.space(.m)) {
            Text(held ? LocalizedStringKey("chat.terminal.held") : "chat.terminal.note")
                .font(metrics.font(.caption))
                .foregroundStyle(theme[.textSecondary])
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("chat.terminal.continueHere") {
                let session = environment.contentPanes.chats.session(conversation.id)
                Task { await session?.reclaim() }
            }
            .disabled(held)
            .accessibilityIdentifier("chat.continueHere")
        }
        .padding(metrics.space(.m))
        .background(theme[.panel], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
        .padding(.horizontal, metrics.space(.m))
    }
}
