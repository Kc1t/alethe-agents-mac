import AletheDesign
import AletheModel
import SwiftUI

struct TerminalWebMenu: View {
    let tab: PaneTab
    let project: Project
    let actions: SidebarActions
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics

    var body: some View {
        if let pane = actions.workspace.document.paneHolding(tab.id)?.pane {
            session(pane)
            WebMenuDivider()
            Button("sidebar.web.openIndividually") { show { $0.openWebPane(pane.id) } }
            Button("pane.web.addToCurrent") { show { $0.addWebProject(project.id); $0.focusWebPane(pane.id) } }
            WebMenuDivider()
            state(pane)
            WebMenuDivider()
            SidebarMenuButton("pane.web.deleteTerminal", symbol: "trash", role: .destructive) { delete(pane) }
        }
    }

    @ViewBuilder private func session(_ pane: Pane) -> some View {
        let folder = tab.workingDirectory ?? project.folder
        if !project.openGrids.isEmpty {
            WebSubmenu("pane.moveToGrid") {
                Button("projectGrid.main") { move(pane.id, to: nil) }
                ForEach(project.openGrids) { grid in
                    Button { move(pane.id, to: grid.id) } label: { Text(verbatim: grid.name) }
                }
            }
        }
        SidebarMenuButton("sidebar.menu.reveal", symbol: "rectangle.topthird.inset.filled") { reveal(pane.id) }
        ChatSwitchMenuItem(tab: tab, symbol: "arrow.2.squarepath")
        if environment.terminals.states[tab.id] != nil && !pane.isDisabled {
            SidebarMenuButton("pane.web.restart", symbol: "power") {
                environment.terminals.restart(tab, in: project, environment: environment)
            }
        }
        SidebarMenuButton("pane.web.openInFinder", symbol: "folder.fill") { OpenInActions.revealInFinder(folder) }
        SidebarMenuButton("pane.web.openInVscode", symbol: "folder.fill") {
            OpenInActions.vsCode(folder, launchers: environment.launchers)
        }
        SidebarMenuButton("pane.web.focusMode", symbol: "rectangle.topthird.inset.filled") {
            reveal(pane.id)
            environment.focusModePaneID = pane.id
        }
        if pane.tabs.count <= 1 {
            Button(pane.isLaneVisible ? LocalizedStringKey("pane.web.hideTabsLane") : "pane.web.showTabsLane") {
                actions.setLaneVisible(!pane.isLaneVisible, for: pane.id)
            }
        }
        SidebarMenuButton("terminalInspector.open", symbol: "info.circle") { environment.inspectedPaneID = pane.id }
    }

    @ViewBuilder private func state(_ pane: Pane) -> some View {
        SidebarMenuButton("sidebar.menu.rename", symbol: "pencil", action: rename)
        SidebarMenuButton(pane.isMinimized ? "sidebar.menu.showInSplit" : "sidebar.menu.hideFromSplit",
                          symbol: "rectangle.split.2x2") { toggleSplit(pane) }
        if pane.content.isTerminal && !pane.isMinimized {
            SidebarMenuButton("pane.web.minimize", symbol: "minus") {
                actions.workspace.update { $0.minimizePane(pane.id) }
            }
        }
        SidebarMenuButton(pane.isRemoteShared ? "pane.web.hideFromRemote" : "pane.web.shareWithRemote",
                          symbol: pane.isRemoteShared ? "iphone.radiowaves.left.and.right" : "iphone") {
            environment.remoteControl.setShared(pane.id, !pane.isRemoteShared)
        }
        .accessibilityIdentifier("remote.share")
        SidebarMenuButton(pane.isDisabled ? "pane.web.reactivate" : "pane.web.disable", symbol: "power") {
            actions.setTabDisabled(tab.id, !pane.isDisabled)
        }
        SidebarMenuButton("pane.web.killTerminal", symbol: "power") {
            environment.terminals.view(for: tab.id)?.terminate()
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

    private func toggleSplit(_ pane: Pane) {
        if pane.isMinimized {
            show { $0.restorePane(pane.id); $0.focusWebPane(pane.id) }
        } else {
            actions.workspace.update { $0.minimizePane(pane.id) }
            for entry in pane.tabs { environment.terminals.suspend(entry.id) }
        }
    }

    private func rename() {
        SidebarRenamePrompt.name(initial: environment.terminals.displayName(of: tab),
            width: metrics.size(280), height: metrics.size(24)) { name in
            let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
            actions.workspace.update { $0.updateTab(tab.id) { $0.title = title } }
        }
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
