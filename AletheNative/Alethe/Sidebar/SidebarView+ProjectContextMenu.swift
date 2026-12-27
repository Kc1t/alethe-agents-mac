import AletheAgents
import AletheDesign
import AletheGit
import AletheGitControl
import AletheModel
import AppKit
import SwiftUI

struct ProjectContextMenu: View {
    let project: Project
    let actions: SidebarActions
    @Environment(\.metrics) private var metrics

    var body: some View {
        if metrics.isWebInterface {
            ProjectWebMenu(project: project, actions: actions)
        } else {
            ProjectNativeMenu(project: project, actions: actions)
        }
    }
}

private struct ProjectNativeMenu: View {
    let project: Project
    let actions: SidebarActions
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics

    var body: some View {
        let doc = actions.workspace.document
        NewTerminalButton(project: project)
        WebMenuDivider()
        SidebarMenuButton("sidebar.rename", symbol: "pencil") {
            SidebarRenamePrompt.name(initial: project.name, width: metrics.size(280), height: metrics.size(24)) { name in
                actions.workspace.update(undoManager: actions.undoManager, actionName: String(localized: "sidebar.rename")) {
                    $0.updateProject(project.id) { $0.name = name }
                }
            }
        }
        SidebarMenuButton("description.menu", symbol: "text.alignleft") {
            DescriptionPrompt.edit(project.id, workspace: actions.workspace, undoManager: actions.undoManager)
        }
        SidebarMenuButton("sidebar.editProject", symbol: "slider.horizontal.3") {
            environment.editorRequest = .editProject(project.id)
        }
        ProjectToolsMenu(project: project, actions: actions)
        SidebarMenuButton("projectSettings.exportEllipsis", symbol: "square.and.arrow.up") {
            ProjectSettingsTransfer.export(project)
        }
        SidebarMenuButton("projectSettings.importEllipsis", symbol: "square.and.arrow.down") {
            ProjectSettingsTransfer.importSettings(into: project.id, workspace: actions.workspace,
                                                   undoManager: actions.undoManager)
        }
        WebSubmenu("sidebar.moveToGroup") {
            SidebarMenuButton("sidebar.ungrouped", symbol: "folder") { actions.move(project.id, to: .ungrouped) }
                .disabled(doc.location(of: project.id) == .ungrouped)
            if !doc.groups.isEmpty { WebMenuDivider() }
            ForEach(doc.groups) { group in
                Button { actions.move(project.id, to: .group(group.id)) } label: { Text(verbatim: group.name) }
                    .disabled(doc.location(of: project.id) == .group(group.id))
            }
        }
        WebMenuDivider()
        if doc.isProjectDisabled(project.id) {
            SidebarMenuButton("sidebar.enableProject", symbol: "play") { actions.setProjectDisabled(project.id, false) }
        } else {
            SidebarMenuButton("sidebar.disableProject", symbol: "pause") {
                actions.setProjectDisabled(project.id, true)
            }
                .disabled(project.panes.isEmpty)
        }
        WebMenuDivider()
        SidebarMenuButton("sidebar.removeProject", symbol: "trash") { actions.remove(project.id) }
    }
}
