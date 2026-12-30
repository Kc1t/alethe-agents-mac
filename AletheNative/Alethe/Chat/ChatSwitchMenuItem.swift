import AletheChat
import AletheModel
import SwiftUI

struct ChatSwitchMenuItem: View {
    let tab: PaneTab
    var symbol: String?
    var title: LocalizedStringKey = "chat.switchToChat"
    @Environment(AppEnvironment.self) private var environment

    private var location: (project: Project, pane: Pane)? {
        environment.workspace?.document.paneHolding(tab.id)
    }

    var body: some View {
        if let location {
            item(location.pane, project: location.project)
        }
    }

    @ViewBuilder private func item(_ pane: Pane, project: Project) -> some View {
        if let session = ChatTerminalActions.chatSession(of: tab, in: pane, project: project,
                                                         environment: environment) {
            button(title) {
                ChatTerminalActions.switchToChat(session, tab: tab.id, pane: pane.id, environment: environment)
            }
            .accessibilityIdentifier("chat.switchToChat")
        } else if ChatTerminalActions.isBlockedByWorktree(tab, in: pane, project: project,
                                                          environment: environment) {
            button("chat.switchToChat.worktree") {}
                .disabled(true)
                .help(Text("chat.switchToChat.worktreeHint"))
        }
    }

    @ViewBuilder private func button(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        if let symbol {
            SidebarMenuButton(title, symbol: symbol, action: action)
        } else {
            Button(title, action: action)
        }
    }
}
