import AletheDesign
import AletheModel
import SwiftUI

struct GroupContextMenu: View {
    @AppStorage(SidebarProjectVisibility.archivedGroupsKey) private var archivedGroups = "[]"
    let group: ProjectGroup
    let actions: SidebarActions
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics

    var body: some View {
        if metrics.isWebInterface { webMenu } else { nativeMenu }
    }

    @ViewBuilder private var webMenu: some View {
        Button("sidebar.web.openIndividually") { open(adding: false) }
        Button("sidebar.web.addToCurrent") { open(adding: true) }
        WebMenuDivider()
        Button("sidebar.menu.editNameColor") { environment.editorRequest = .editGroup(group.id) }
        Button("sidebar.menu.quickRename", action: rename)
        Button("sidebar.menu.createSubgroup") { environment.editorRequest = .newGroup(parent: group.id) }
        Button("sidebar.menu.designLayout") { environment.editorRequest = .layoutDesigner(.group(group.id)) }
        if group.parentID != nil {
            Button("sidebar.web.makeRoot") {
                actions.workspace.update { $0.moveGroup(group.id, toParent: nil, at: Int.max) }
            }
        } else {
            let doc = actions.workspace.document
            let parents = doc.groups.filter { !doc.isGroup($0.id, inside: group.id) }
            WebSubmenu("sidebar.menu.moveToOtherGroup") {
                ForEach(parents) { parent in
                    Button { actions.workspace.update { $0.moveGroup(group.id, toParent: parent.id, at: Int.max) } }
                        label: { Text(verbatim: parent.name) }
                }
            }
            .disabled(parents.isEmpty)
        }
        Button(group.isCollapsed ? LocalizedStringKey("sidebar.menu.expand") : "sidebar.menu.collapse") {
            actions.setCollapsed(group.id, !group.isCollapsed)
        }
        SidebarMenuButton("sidebar.web.archiveGroup", symbol: "archivebox") {
            archivedGroups = SidebarProjectVisibility.settingGroup(archivedGroups, group: group.id,
                profile: environment.profileID, enabled: true)
        }
        Button(group.suspended == true ? LocalizedStringKey("sidebar.menu.reactivateGroup")
            : "sidebar.menu.suspendGroup") {
            if group.suspended == true { actions.resumeGroup(group.id) } else { actions.suspendGroup(group) }
        }
        WebMenuDivider()
        Button("sidebar.menu.deleteGroupKeepProjects") { actions.deleteGroup(group.id) }
        Button("sidebar.menu.deleteGroupAndProjects", role: .destructive) { actions.deleteGroupAndProjects(group) }
    }

    private var isEmpty: Bool {
        let doc = actions.workspace.document
        return !doc.groups.contains { doc.isGroup($0.id, inside: group.id) && !$0.projectIDs.isEmpty }
    }

    @ViewBuilder private var nativeMenu: some View {
        SidebarMenuButton("sidebar.openOnlyGroup", symbol: "rectangle") { open(adding: false) }
            .disabled(isEmpty)
        SidebarMenuButton("sidebar.addGroupToTab", symbol: "rectangle.badge.plus") { open(adding: true) }
            .disabled(isEmpty)
        WebMenuDivider()
        SidebarMenuButton("sidebar.editGroup", symbol: "pencil") { environment.editorRequest = .editGroup(group.id) }
        SidebarMenuButton("sidebar.newProjectHere", symbol: "plus") {
            environment.editorRequest = .newProject(.group(group.id))
        }
        SidebarMenuButton("sidebar.newSubgroup", symbol: "folder.badge.plus") {
            environment.editorRequest = .newGroup(parent: group.id)
        }
        WebMenuDivider()
        if group.suspended == true {
            SidebarMenuButton("sidebar.resumeGroup", symbol: "play") { actions.resumeGroup(group.id) }
        } else {
            SidebarMenuButton("sidebar.suspendGroupEllipsis", symbol: "pause") { actions.suspendGroup(group) }
        }
        WebMenuDivider()
        SidebarMenuButton("sidebar.deleteGroup", symbol: "trash") { actions.deleteGroup(group.id) }
        SidebarMenuButton("sidebar.deleteGroupAndProjects", symbol: "trash", role: .destructive) {
            actions.deleteGroupAndProjects(group)
        }
    }

    private func open(adding: Bool) {
        actions.openGroup(group.id, adding: adding, web: metrics.isWebInterface)
        if metrics.isWebInterface { environment.showingHome = false }
    }

    private func rename() {
        SidebarRenamePrompt.name(initial: group.name, width: metrics.size(280), height: metrics.size(24)) { name in
            actions.workspace.update { $0.updateGroup(group.id) { $0.name = name } }
        }
    }
}
