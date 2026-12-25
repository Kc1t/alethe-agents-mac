import AletheDesign
import AletheModel
import SwiftUI

struct ProjectGridsSubmenu: View {
    let project: Project
    let workspace: WorkspaceModel
    let environment: AppEnvironment
    let undoManager: UndoManager?
    let isWeb: Bool
    @AppStorage(ProjectGridTabsVisibility.key) private var hiddenGridTabs = ""
    @AppStorage(ProjectGridTabsVisibility.tabsKey) private var hiddenTabs = ""

    var body: some View {
        SidebarMenuButton("projectGrid.main", symbol: "terminal") { show(nil) }
        ForEach(project.openGrids) { grid in
            WebSubmenu(verbatim: grid.name, symbol: "square.grid.2x2") { items(for: grid.id) }
        }
        if !project.archivedGrids.isEmpty {
            let title = format("projectGrid.web.archived", project.archivedGrids.count)
            WebSubmenu(verbatim: title, symbol: "archivebox") {
                ForEach(project.archivedGrids) { grid in
                    Button { restore(grid.id) } label: { Text(verbatim: grid.name) }
                }
            }
        }
        WebMenuDivider()
        SidebarMenuButton("projectGrid.newEllipsis", symbol: "plus") {
            ProjectGridPrompts.createGrid(in: project.id, workspace: workspace, undoManager: undoManager)
        }
        if isWeb {
            if !project.namedGrids.isEmpty {
                SidebarMenuButton("projectGrid.web.manage", symbol: "slider.horizontal.3") {
                    ProjectGridManager.show(for: project.id, environment: environment, workspace: workspace,
                                            undoManager: undoManager)
                }
            }
            let hidden = ProjectGridTabsVisibility.isHidden(project.id, in: hiddenGridTabs)
            SidebarMenuButton(hidden ? "projectGrid.web.showTabs" : "projectGrid.web.hideTabs",
                              symbol: hidden ? "chevron.down" : "chevron.up") {
                hiddenGridTabs = ProjectGridTabsVisibility.toggled(project.id, in: hiddenGridTabs)
            }
        }
    }

    @ViewBuilder private func items(for grid: ProjectGridID) -> some View {
        SidebarMenuButton("projectGrid.manage.openGrid", symbol: "arrow.up.forward.square") { show(grid) }
        SidebarMenuButton("projectGrid.web.newTerminalHere", symbol: "plus") {
            show(grid)
            environment.editorRequest = .newTerminal(project.id)
        }
        WebMenuDivider()
        SidebarMenuButton("projectGrid.web.rename", symbol: "pencil") {
            ProjectGridPrompts.renameGrid(grid, in: project.id, workspace: workspace, undoManager: undoManager)
        }
        if isWeb {
            let tabHidden = ProjectGridTabsVisibility.isTabHidden(grid, in: project.id, stored: hiddenTabs)
            SidebarMenuButton(tabHidden ? "projectGrid.web.showTab" : "projectGrid.web.hideTab",
                              symbol: tabHidden ? "eye" : "eye.slash") { toggleTab(grid, hiding: !tabHidden) }
        }
        SidebarMenuButton("projectGrid.web.archive", symbol: "archivebox") {
            ProjectGridArchive.archive(grid, in: project.id, environment: environment, workspace: workspace,
                                       undoManager: undoManager)
        }
        WebMenuDivider()
        SidebarMenuButton("projectGrid.web.delete", symbol: "trash", role: .destructive) {
            ProjectGridPrompts.deleteGrid(grid, in: project.id, workspace: workspace, undoManager: undoManager)
        }
    }

    private func show(_ grid: ProjectGridID?) {
        workspace.update { $0.activateGrid(grid, in: project.id) }
        environment.showingHome = false
    }

    private func restore(_ grid: ProjectGridID) {
        ProjectGridArchive.restore(grid, in: project.id, environment: environment, workspace: workspace,
                                   undoManager: undoManager)
    }

    private func toggleTab(_ grid: ProjectGridID, hiding: Bool) {
        hiddenTabs = ProjectGridTabsVisibility.tabToggled(grid, in: project.id, stored: hiddenTabs)
        if hiding, project.shownGridID == grid { workspace.update { $0.activateGrid(nil, in: project.id) } }
    }
}
