import AletheDesign
import AletheModel
import SwiftUI

struct PaneHeaderMoreMenu: View {
    let tab: PaneTab
    let pinned: Bool
    let isLaneVisible: Bool
    let canHideLane: Bool
    let onToggleTopbar: () -> Void
    let onToggleLane: () -> Void
    let onHandoff: (() -> Void)?
    @Environment(AppEnvironment.self) private var environment

    private var location: (project: Project, pane: Pane)? {
        environment.workspace?.document.paneHolding(tab.id)
    }
    private var isShell: Bool { ["shell", "wsl"].contains(tab.agent) }

    var body: some View {
        WebMenu(content: { items }, label: {
            Label("pane.web.moreActions", systemImage: "ellipsis")
        }, trailing: true, headerPinned: pinned)
        .fixedSize()
        .help(Text("pane.web.moreActions"))
        .accessibilityLabel(Text("pane.web.moreActions"))
        .accessibilityIdentifier("pane.more")
    }

    @ViewBuilder private var items: some View {
        if !isShell {
            Button("pane.web.recentChats") { environment.editorRequest = .conversations(location?.project.id) }
        }
        if let onHandoff {
            Button("pane.web.handoff", action: onHandoff)
        }
        if let location, let session = ChatTerminalActions.chatSession(of: tab, in: location.pane,
                                                                        project: location.project,
                                                                        environment: environment) {
            Button("chat.switchToChat") {
                ChatTerminalActions.switchToChat(session, tab: tab.id, pane: location.pane.id, environment: environment)
            }
        }
        Button("pane.web.openInVscode") {
            if let project = location?.project {
                OpenInActions.vsCode(tab.workingDirectory ?? project.folder, launchers: environment.launchers)
            }
        }
        if environment.terminals.states[tab.id] != nil {
            Button("pane.web.restart") {
                if let project = location?.project {
                    environment.terminals.restart(tab, in: project, environment: environment)
                }
            }
            .disabled(location?.pane.isDisabled == true)
        }
        WebMenuDivider()
        Button(pinned ? LocalizedStringKey("pane.web.unpinTopbar") : "pane.web.pinTopbar", action: onToggleTopbar)
        if canHideLane {
            Button(isLaneVisible ? LocalizedStringKey("pane.web.hideTabsLane") : "pane.web.showTabsLane",
                   action: onToggleLane)
        }
    }
}
