import AletheChat
import AletheDesign
import AletheModel
import SwiftUI

struct SidebarFileMenu: View {
    let pane: Pane
    let project: Project
    let actions: SidebarActions
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics

    private var path: String { pane.content.filePath ?? "" }
    private var isMarkdown: Bool { ["md", "markdown"].contains(URL(filePath: path).pathExtension.lowercased()) }
    private var picked: Bool { SidebarPickModel.shared.pick.offersMenu(for: pane.id) }

    private var chat: ChatConversation? {
        pane.content.chatConversationId.flatMap { environment.contentPanes.chats.shown($0) }
    }

    var body: some View {
        if metrics.isWebInterface, picked {
            SidebarPickedMenu(actions: actions)
        } else {
            items
        }
    }

    @ViewBuilder private var items: some View {
        if metrics.isWebInterface { opening }
        if metrics.isWebInterface, let conversation = pane.content.chatConversationId {
            SidebarChatMenu(pane: pane, conversation: conversation, actions: actions)
        } else {
            nativeItems
        }
    }

    @ViewBuilder private var nativeItems: some View {
        if let chat {
            SidebarMenuButton("chat.more.rename", symbol: "pencil") {
                ChatPaneMenus.rename(chat, environment: environment)
            }
            if !chat.cwd.isEmpty {
                SidebarMenuButton("pane.web.openInFinder", symbol: "folder.fill") {
                    OpenInActions.revealInFinder(chat.cwd)
                }
                SidebarMenuButton("pane.web.openInVscode", symbol: "chevron.left.forwardslash.chevron.right") {
                    OpenInActions.vsCode(chat.cwd, launchers: environment.launchers)
                }
            }
            WebMenuDivider()
        }
        if !path.isEmpty { fileItems }
        SidebarMenuButton(chat == nil ? "terminal.close" : "chat.pane.close", symbol: chat == nil ? "xmark" : "trash",
                          role: .destructive, action: close)
    }

    @ViewBuilder private var opening: some View {
        PaneGridSubmenu(pane: pane.id, project: project)
        SidebarMenuButton("sidebar.menu.reveal", symbol: "rectangle.topthird.inset.filled") {
            show { $0.focusWebPane(pane.id) }
        }
        if pane.content.chatConversationId == nil {
            SidebarMenuButton("terminalInspector.open", symbol: "info.circle") { environment.inspectedPaneID = pane.id }
        }
        WebMenuDivider()
        Button("sidebar.web.openIndividually") { show { $0.openWebPane(pane.id) } }
        Button("pane.web.addToCurrent") { show { $0.addWebProject(project.id); $0.focusWebPane(pane.id) } }
        WebMenuDivider()
    }

    @ViewBuilder private var fileItems: some View {
        if metrics.isWebInterface, isMarkdown {
            SidebarMenuButton("rightSidebar.files.openMarkdown", symbol: "sidebar.right") {
                NotificationCenter.default.post(name: .sidebarOpenMarkdown, object: URL(filePath: path))
                environment.rightSidebarTab = DocsView.tabID
                environment.rightSidebarVisible = true
            }
        }
        SidebarMenuButton("sidebar.revealInFinder", symbol: "folder") { OpenInActions.revealInFinder(path) }
        WebMenuDivider()
    }

    private func show(_ change: @escaping (inout WorkspaceDocument) -> Void) {
        actions.workspace.update { change(&$0) }
        environment.showingHome = false
    }

    private func close() {
        if let chat {
            ChatPaneMenus.close(pane.id, name: chat.title, environment: environment)
        } else {
            actions.workspace.update { $0.closePane(pane.id) }
        }
    }
}
