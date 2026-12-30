import AletheChat
import AletheDesign
import AletheModel
import SwiftUI

@MainActor
enum ChatPaneMenus {
    static func rename(_ conversation: ChatConversation, environment: AppEnvironment) {
        let metrics = environment.metrics
        SidebarRenamePrompt.name(initial: conversation.title, width: metrics.size(280),
                                 height: metrics.size(24)) { name in
            Task { await environment.contentPanes.chats.rename(conversation.id, to: name, environment: environment) }
        }
    }

    static func close(_ pane: PaneID, name: String, environment: AppEnvironment) {
        let shown = name.isEmpty ? String(localized: "chat.untitled") : name
        Task {
            guard await WebDialogCenter.shared.confirm(
                format("chat.pane.confirmClose", shown), confirmTitle: String(localized: "chat.pane.close"),
                destructive: true) else { return }
            environment.workspace?.update { $0.closePane(pane) }
        }
    }
}

struct ChatPaneMenuItems: View {
    let conversation: ChatConversation?
    let busy: Bool
    let paneID: PaneID
    let project: Project
    var onFind: (() -> Void)?
    @Environment(AppEnvironment.self) private var environment

    private var hasMessages: Bool { conversation?.messages.isEmpty == false }
    private var folder: String { conversation?.cwd ?? project.folder }

    var body: some View {
        if let conversation {
            session(conversation)
            if hasMessages {
                if let onFind { SidebarMenuButton("chat.find.open", symbol: "magnifyingglass", action: onFind) }
                SidebarMenuButton("chat.more.export", symbol: "square.and.arrow.down") {
                    ChatTerminalActions.export(conversation)
                }
            }
            SidebarMenuButton("chat.more.rename", symbol: "pencil") {
                ChatPaneMenus.rename(conversation, environment: environment)
            }
            WebMenuDivider()
        }
        SidebarMenuButton("pane.web.openInVscode", symbol: "chevron.left.forwardslash.chevron.right") {
            OpenInActions.vsCode(folder, launchers: environment.launchers)
        }
        SidebarMenuButton("pane.web.openInFinder", symbol: "folder.fill") { OpenInActions.revealInFinder(folder) }
        WebMenuDivider()
        PaneGridSubmenu(pane: paneID, project: project)
        SidebarMenuButton("chat.pane.close", symbol: "trash", role: .destructive) {
            ChatPaneMenus.close(paneID, name: conversation?.title ?? "", environment: environment)
        }
    }

    @ViewBuilder private func session(_ conversation: ChatConversation) -> some View {
        let other = ChatConversationMoves.otherAgent(than: conversation.agent)
        let opens = ChatTerminalSwitch.canOpenInTerminal(conversation, busy: busy)
        if hasMessages && !busy {
            SidebarMenuButton(LocalizedStringKey(format("chat.more.continueIn", ChatText.name(other))),
                              symbol: "arrow.left.arrow.right") {
                ChatTerminalActions.continueIn(other, from: conversation, pane: paneID, environment: environment)
            }
        }
        if opens {
            SidebarMenuButton("chat.more.openInTerminal", symbol: "terminal") {
                ChatTerminalActions.openInTerminal(conversation, environment: environment)
            }
        }
        if opens || (hasMessages && !busy) { WebMenuDivider() }
    }
}

struct PaneGridSubmenu: View {
    let pane: PaneID
    let project: Project
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        if !project.openGrids.isEmpty {
            WebSubmenu("pane.moveToGrid", symbol: "square.grid.2x2") {
                Button("projectGrid.main") { move(to: nil) }
                ForEach(project.openGrids) { grid in
                    Button { move(to: grid.id) } label: { Text(verbatim: grid.name) }
                }
            }
        }
    }

    private func move(to grid: ProjectGridID?) {
        environment.workspace?.update { $0.movePane(pane, toGrid: grid) }
    }
}

struct ChatTerminalBanner: View {
    let conversation: ChatConversation
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    private var held: Bool { ChatTerminalActions.holdsSession(conversation, environment: environment) }

    var body: some View {
        HStack(spacing: metrics.size(10)) {
            Text(held ? LocalizedStringKey("chat.terminal.held") : "chat.terminal.note")
                .font(metrics.font(size: 12))
                .foregroundStyle(theme[.fgMuted])
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("chat.terminal.continueHere") {
                let session = environment.contentPanes.chats.session(conversation.id)
                Task { await session?.reclaim() }
            }
            .buttonStyle(ChatBannerButtonStyle())
            .disabled(held)
            .accessibilityIdentifier("chat.continueHere")
        }
        .padding(.leading, metrics.size(12))
        .padding([.vertical, .trailing], metrics.size(6))
        .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
    }
}
