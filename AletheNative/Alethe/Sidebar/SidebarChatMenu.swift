import AletheChat
import AletheDesign
import AletheModel
import SwiftUI

struct SidebarChatMenu: View {
    let pane: Pane
    let conversation: String
    let actions: SidebarActions
    @Environment(AppEnvironment.self) private var environment

    private var chats: ChatPaneSessions { environment.contentPanes.chats }

    var body: some View {
        if let chat = chats.shown(conversation) {
            SidebarMenuButton("sidebar.menu.rename", symbol: "pencil") {
                ChatPaneMenus.rename(chat, environment: environment)
            }
        }
        SidebarMenuButton(pane.isMinimized ? "sidebar.menu.showInSplit" : "sidebar.menu.hideFromSplit",
                          symbol: "rectangle.split.2x2", action: toggleSplit)
        SidebarMenuButton(pane.isDisabled ? "pane.web.reactivate" : "pane.web.disable", symbol: "power") {
            let disabled = !pane.isDisabled
            actions.workspace.update { $0.setDisabled(pane.id, disabled) }
            if disabled { stop() }
        }
        SidebarMenuButton("pane.web.killTerminal", symbol: "power") {
            actions.workspace.update { $0.minimizePane(pane.id) }
            stop()
        }
        WebMenuDivider()
        SidebarMenuButton("pane.web.deleteTerminal", symbol: "trash", role: .destructive) {
            ChatPaneMenus.close(pane.id, name: chats.title(of: conversation), environment: environment)
        }
    }

    private func toggleSplit() {
        if pane.isMinimized {
            actions.workspace.update { $0.focusWebPane(pane.id) }
            environment.showingHome = false
        } else {
            actions.workspace.update { $0.minimizePane(pane.id) }
        }
    }

    private func stop() {
        guard let session = chats.session(conversation) else { return }
        Task { await session.stop() }
    }
}
