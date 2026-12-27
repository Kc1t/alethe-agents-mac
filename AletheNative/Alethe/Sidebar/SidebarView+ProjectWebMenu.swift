import AletheDesign
import AletheModel
import SwiftUI

struct ProjectWebMenu: View {
    let project: Project
    let actions: SidebarActions
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics

    var body: some View {
        Button("projectGrid.web.create") {
            ProjectGridPrompts.createGrid(in: project.id, workspace: actions.workspace,
                                             undoManager: actions.undoManager)
        }
        SidebarMenuButton("sidebar.web.openIndividually", symbol: "folder.fill") {
            show { $0.openWebProject(project.id) }
        }
        SidebarMenuButton("sidebar.web.addToCurrent", symbol: "plus") { show { $0.addWebProject(project.id) } }
        WebMenuDivider()
        SidebarMenuButton("sidebar.menu.editNameColor", symbol: "pencil") {
            environment.editorRequest = .editProject(project.id)
        }
        SidebarMenuButton("sidebar.menu.exportConfig", symbol: "arrow.down.to.line") {
            let groups = actions.workspace.document.groups
            WebProjectTransfer.export(project, group: groups.first { $0.projectIDs.contains(project.id) }?.id)
        }
        SidebarMenuButton("sidebar.menu.importConfig", symbol: "arrow.up.to.line") {
            WebProjectTransfer.importProject(nextTo: project.id, workspace: actions.workspace,
                                             undoManager: actions.undoManager)
        }
        SidebarMenuButton("sidebar.menu.quickRename", symbol: "pencil", action: rename)
        SidebarMenuButton("sidebar.menu.newTerminalHere", symbol: "plus") {
            environment.editorRequest = .newTerminal(project.id)
        }
            .accessibilityIdentifier("terminal.new")
        if environment.features.isOn(.browser) {
            SidebarMenuButton("menu.addBrowser", symbol: "globe") {
                environment.editorRequest = .addBrowser(project.id)
            }
        }
        ProjectExtensionItems(project: project, actions: actions)
        SidebarMenuButton("sidebar.menu.designLayout", symbol: "rectangle.split.2x2") {
            environment.editorRequest = .layoutDesigner(.project(project.id))
        }
        ProjectGraphItem(project: project)
        placement
        visibility
        WebSubmenu("sidebar.menu.more", symbol: "ellipsis") { ProjectToolsMenu(project: project, actions: actions) }
        WebMenuDivider()
        SidebarMenuButton("sidebar.menu.deleteProject", symbol: "trash", role: .destructive, action: delete)
    }

    @ViewBuilder private var placement: some View {
        let doc = actions.workspace.document
        let location = doc.location(of: project.id)
        let targets = doc.groups.filter { location != .group($0.id) }
        if location != .ungrouped {
            SidebarMenuButton("sidebar.menu.removeFromGroup", symbol: "arrow.right.to.line") {
                actions.move(project.id, to: .ungrouped)
            }
        }
        if !targets.isEmpty {
            WebSubmenu("sidebar.menu.moveToGroup", symbol: "arrow.right.to.line") {
                ForEach(targets) { group in
                    Button { actions.move(project.id, to: .group(group.id)) } label: { Text(verbatim: group.name) }
                }
            }
        }
    }

    @ViewBuilder private var visibility: some View {
        let hidden = project.hidden == true
        let disabled = actions.workspace.document.isProjectDisabled(project.id)
        SidebarMenuButton("sidebar.web.archiveProject", symbol: "archivebox") {
            actions.workspace.update { $0.updateProject(project.id) { $0.archived = true } }
        }
        SidebarMenuButton(hidden ? "sidebar.web.unhideProject" : "sidebar.web.hideProject",
                          symbol: hidden ? "eye" : "eye.slash") {
            actions.workspace.update { $0.updateProject(project.id) { $0.hidden = !hidden } }
        }
        SidebarMenuButton(disabled ? "sidebar.menu.reactivateProject" : "sidebar.menu.disableProject",
                          symbol: "power") {
            actions.setProjectDisabled(project.id, !disabled)
        }
        .disabled(project.panes.isEmpty)
    }

    private func show(_ change: @escaping (inout WorkspaceDocument) -> Void) {
        actions.workspace.update { change(&$0) }
        environment.showingHome = false
    }

    private func rename() {
        SidebarRenamePrompt.name(initial: project.name, width: metrics.size(280), height: metrics.size(24)) { name in
            actions.workspace.update(undoManager: actions.undoManager,
                                     actionName: String(localized: "sidebar.rename")) {
                $0.updateProject(project.id) { $0.name = name }
            }
        }
    }

    private func delete() {
        Task {
            guard await WebDialogCenter.shared.confirm(
                format("sidebar.menu.confirmDeleteProject", project.name, project.panes.count),
                confirmTitle: String(localized: "sidebar.menu.deleteProject"), destructive: true) else { return }
            actions.remove(project.id)
        }
    }
}
