import AletheDesign
import AletheModel
import SwiftUI

struct TerminalWebMenu: View {
    let tab: PaneTab
    let project: Project
    let actions: SidebarActions
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @State private var showsMore = false

    var body: some View {
        if let pane = actions.workspace.document.paneHolding(tab.id)?.pane {
            frequent(pane)
            WebMenuDivider()
            WebSubmenu("terminalMenu.openIn", symbol: "arrow.up.right.square") { openIn }
            WebSubmenu("terminalMenu.process", symbol: "terminal") { process(pane) }
            WebMenuDisclosure("terminalMenu.more", symbol: "ellipsis", isOpen: $showsMore)
            if showsMore {
                VStack(alignment: .leading, spacing: 0) { more(pane) }.padding(.leading, metrics.size(16))
            }
            WebMenuDivider()
            SidebarMenuButton("pane.web.deleteTerminal", symbol: "trash", role: .destructive) { delete(pane) }
        }
    }

    @ViewBuilder private func frequent(_ pane: Pane) -> some View {
        SidebarMenuButton("sidebar.menu.rename", symbol: "pencil") { SidebarNaming.shared.begin(.tab(tab.id)) }
        SidebarMenuButton("terminalMenu.openAlone", symbol: "macwindow") { show { $0.openWebPane(pane.id) } }
        SidebarMenuButton("terminalMenu.fullScreen", symbol: "arrow.up.left.and.arrow.down.right") {
            reveal(pane.id)
            environment.focusModePaneID = pane.id
        }
        if pane.isMinimized {
            SidebarMenuButton("terminalMenu.restore", symbol: "eye") { reveal(pane.id) }
        } else if pane.content.isTerminal {
            SidebarMenuButton("terminalMenu.minimize", symbol: "minus") {
                actions.workspace.update { $0.minimizePane(pane.id) }
            }
        }
    }

    @ViewBuilder private var openIn: some View {
        let folder = tab.workingDirectory ?? project.folder
        SidebarMenuButton("terminalMenu.finder", symbol: "folder.fill") { OpenInActions.revealInFinder(folder) }
        SidebarMenuButton("theme.vscode", symbol: "chevron.left.forwardslash.chevron.right") {
            OpenInActions.vsCode(folder, launchers: environment.launchers)
        }
        ChatSwitchMenuItem(tab: tab, symbol: "bubble.left.and.bubble.right", title: "addContent.chat")
    }

    @ViewBuilder private func process(_ pane: Pane) -> some View {
        if environment.terminals.states[tab.id] != nil && !pane.isDisabled {
            SidebarMenuButton("pane.web.restart", symbol: "arrow.clockwise") {
                environment.terminals.restart(tab, in: project, environment: environment)
            }
        }
        SidebarMenuButton(pane.isDisabled ? "terminalMenu.resume" : "terminalMenu.pause",
                          symbol: pane.isDisabled ? "play" : "pause") {
            actions.setTabDisabled(tab.id, !pane.isDisabled)
        }
        SidebarMenuButton("terminalMenu.endProcess", symbol: "stop") {
            environment.terminals.view(for: tab.id)?.terminate()
        }
        .disabled(environment.terminals.view(for: tab.id) == nil)
    }

    @ViewBuilder private func more(_ pane: Pane) -> some View {
        if !project.openGrids.isEmpty {
            WebSubmenu("pane.moveToGrid", symbol: "square.grid.2x2") { grids(pane) }
        }
        SidebarMenuButton("terminalMenu.addToCurrent", symbol: "plus") {
            show { $0.addWebProject(project.id); $0.focusWebPane(pane.id) }
        }
        if pane.tabs.count <= 1 {
            SidebarMenuButton(pane.isLaneVisible ? "terminalMenu.hideTabs" : "terminalMenu.showTabs",
                              symbol: "rectangle.split.1x2") {
                actions.setLaneVisible(!pane.isLaneVisible, for: pane.id)
            }
        }
        SidebarMenuButton(pane.isRemoteShared ? "terminalMenu.hideFromPhone" : "terminalMenu.showOnPhone",
                          symbol: pane.isRemoteShared ? "iphone.radiowaves.left.and.right" : "iphone") {
            environment.remoteControl.setShared(pane.id, !pane.isRemoteShared)
        }
        .accessibilityIdentifier("remote.share")
        SidebarMenuButton("terminalMenu.details", symbol: "info.circle") { environment.inspectedPaneID = pane.id }
    }

    @ViewBuilder private func grids(_ pane: Pane) -> some View {
        Button("projectGrid.main") { move(pane.id, to: nil) }.disabled(pane.gridID == nil)
        ForEach(project.openGrids) { grid in
            Button { move(pane.id, to: grid.id) } label: { Text(verbatim: grid.name) }
                .disabled(pane.gridID == grid.id)
        }
    }

    private func show(_ change: @escaping (inout WorkspaceDocument) -> Void) {
        actions.workspace.update { change(&$0) }
        environment.showingHome = false
    }

    private func reveal(_ pane: PaneID) {
        show { $0.focusWebPane(pane) }
        environment.terminals.markRead(tab.id)
        Task { environment.terminals.view(for: tab.id)?.focus() }
    }

    private func delete(_ pane: Pane) {
        Task {
            guard await WebDialogCenter.shared.confirm(
                format("pane.web.confirmDeleteTerminal", environment.terminals.displayName(of: tab)),
                confirmTitle: String(localized: "pane.web.deleteTerminal"), destructive: true) else { return }
            for entry in pane.tabs { actions.closeTab(entry.id) }
        }
    }

    private func move(_ pane: PaneID, to grid: ProjectGridID?) {
        actions.workspace.update(undoManager: actions.undoManager, actionName: String(localized: "undo.move")) {
            $0.movePane(pane, toGrid: grid)
        }
    }
}
