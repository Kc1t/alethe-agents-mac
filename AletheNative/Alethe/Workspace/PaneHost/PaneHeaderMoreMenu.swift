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
            Label { Text("pane.web.moreActions") } icon: { WebIcon("ellipsis").webProfileSized(12) }
        }, trailing: true, headerPinned: pinned)
        .fixedSize()
        .help(Text("pane.web.moreActions"))
        .accessibilityLabel(Text("pane.web.moreActions"))
        .accessibilityIdentifier("pane.more")
    }

    @ViewBuilder private var items: some View {
        if !isShell {
            SidebarMenuButton("pane.web.recentChats", symbol: "clock") {
                environment.editorRequest = .conversations(location?.project.id)
            }
        }
        ChatSwitchMenuItem(tab: tab, symbol: "arrow.2.squarepath")
        if let onHandoff {
            SidebarMenuButton("pane.web.handoff", symbol: "arrow.left.arrow.right", action: onHandoff)
        }
        SidebarMenuButton("pane.web.openInVscode", symbol: "chevron.left.forwardslash.chevron.right") {
            if let project = location?.project {
                OpenInActions.vsCode(tab.workingDirectory ?? project.folder, launchers: environment.launchers)
            }
        }
        if environment.terminals.states[tab.id] != nil {
            SidebarMenuButton("pane.web.restart", symbol: "arrow.triangle.2.circlepath") {
                if let project = location?.project {
                    environment.terminals.restart(tab, in: project, environment: environment)
                }
            }
            .disabled(location?.pane.isDisabled == true)
        }
        WebMenuDivider()
        SidebarMenuButton(pinned ? "pane.web.unpinTopbar" : "pane.web.pinTopbar", symbol: pinned ? "pin.slash" : "pin",
                          action: onToggleTopbar)
        if canHideLane {
            SidebarMenuButton(isLaneVisible ? "pane.web.hideTabsLane" : "pane.web.showTabsLane",
                              symbol: "sidebar.left", action: onToggleLane)
        }
    }
}
