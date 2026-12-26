import AletheDesign
import AletheModel
import SwiftUI

struct ProjectGridManagerRow: View {
    let grid: ProjectGrid
    let project: Project
    let workspace: WorkspaceModel
    let environment: AppEnvironment
    let undoManager: UndoManager?
    let finish: (WebDialogCenter.Outcome) -> Void
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @AppStorage(ProjectGridTabsVisibility.tabsKey) private var hiddenTabs = ""
    @State private var hovering = false

    private var hidden: Bool { ProjectGridTabsVisibility.isTabHidden(grid.id, in: project.id, stored: hiddenTabs) }
    private var working: Bool {
        ProjectGridArchive.isWorking(grid.id, in: project.id, environment: environment, workspace: workspace)
    }
    private var shown: Bool { !grid.isArchived && project.shownGridID == grid.id }

    var body: some View {
        HStack(spacing: metrics.size(8)) {
            Image(systemName: grid.isArchived ? "archivebox" : "square.grid.2x2")
                .font(metrics.font(size: 11)).foregroundStyle(theme[shown ? .accent : .fgMuted])
                .frame(width: metrics.size(16))
            Text(verbatim: grid.name).font(metrics.font(size: 12.5, weight: .medium)).lineLimit(1)
                .foregroundStyle(theme[grid.isArchived || hidden ? .fgMuted : .fg])
            Text(verbatim: String(project.panes(in: grid.id).count))
                .font(metrics.font(size: 11)).foregroundStyle(theme[.fgFaint])
            badges
            Spacer(minLength: 0)
            quickAction.opacity(hovering ? 1 : 0)
            WebMenu(content: { menu }, label: {
                Image(systemName: "ellipsis").font(metrics.font(size: 12)).foregroundStyle(theme[.fgMuted])
                    .frame(width: metrics.size(24), height: metrics.size(24)).contentShape(Rectangle())
            }, trailing: true)
            .help(Text("projectGrid.web.options"))
            .accessibilityIdentifier("projectGrid.manage.menu.\(grid.id.rawValue)")
        }
        .padding(.horizontal, metrics.size(8))
        .frame(minHeight: metrics.size(34))
        .background(theme[.panelHover].opacity(hovering ? 1 : 0), in: RoundedRectangle(cornerRadius: metrics.size(6)))
        .padding(.horizontal, -metrics.size(8))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(count: 2, perform: open)
        .webContextMenu { menu }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("projectGrid.manage.\(grid.id.rawValue)")
    }

    @ViewBuilder private var badges: some View {
        if working { badge("projectGrid.manage.working", token: .statusWorking) }
        if shown { badge("projectGrid.manage.shown", token: .accent) }
        if hidden, !grid.isArchived { badge("projectGrid.manage.tabHidden", token: .fgFaint) }
    }

    private func badge(_ title: LocalizedStringKey, token: ThemeToken) -> some View {
        Text(title).font(metrics.monoFont(size: 9.5)).foregroundStyle(theme[token]).lineLimit(1)
            .padding(.horizontal, metrics.size(5)).padding(.vertical, metrics.size(1))
            .overlay(RoundedRectangle(cornerRadius: metrics.size(4))
                .strokeBorder(theme[.border], lineWidth: metrics.size(1)))
            .fixedSize()
    }

    @ViewBuilder private var quickAction: some View {
        if grid.isArchived {
            action("projectGrid.web.restore", id: "restore", perform: restore)
        } else {
            action("projectGrid.web.archiveShort", id: "archive", perform: archive)
        }
    }

    private func action(_ title: LocalizedStringKey, id: String, perform: @escaping () -> Void) -> some View {
        Button(title, action: perform)
            .buttonStyle(AletheButtonStyle(size: .small))
            .accessibilityIdentifier("projectGrid.manage.\(id).\(grid.id.rawValue)")
    }

    @ViewBuilder private var menu: some View {
        if grid.isArchived {
            SidebarMenuButton("projectGrid.web.restore", symbol: "arrow.uturn.backward", action: restore)
            SidebarMenuButton("projectGrid.manage.restoreOpen", symbol: "arrow.up.forward.square", action: open)
        } else {
            SidebarMenuButton("projectGrid.manage.openGrid", symbol: "arrow.up.forward.square", action: open)
            SidebarMenuButton("projectGrid.web.newTerminalHere", symbol: "plus", action: newTerminal)
        }
        WebMenuDivider()
        SidebarMenuButton("projectGrid.web.rename", symbol: "pencil") { request(.rename) }
        if !grid.isArchived {
            SidebarMenuButton(hidden ? "projectGrid.web.showTab" : "projectGrid.web.hideTab",
                              symbol: hidden ? "eye" : "eye.slash", action: toggleTab)
            SidebarMenuButton("projectGrid.web.archive", symbol: "archivebox", action: archive)
        }
        WebMenuDivider()
        SidebarMenuButton("projectGrid.web.delete", symbol: "trash", role: .destructive) { request(.delete) }
    }

    private func open() {
        if grid.isArchived {
            ProjectGridArchive.restore(grid.id, in: project.id, environment: environment, workspace: workspace,
                                       undoManager: undoManager)
        } else {
            workspace.update { $0.activateGrid(grid.id, in: project.id) }
            environment.showingHome = false
        }
        finish(.cancelled)
    }

    private func newTerminal() {
        workspace.update { $0.activateGrid(grid.id, in: project.id) }
        environment.showingHome = false
        environment.editorRequest = .newTerminal(project.id)
        finish(.cancelled)
    }

    private func restore() {
        ProjectGridArchive.restore(grid.id, in: project.id, environment: environment, workspace: workspace,
                                   undoManager: undoManager)
    }

    private func archive() {
        guard working else {
            ProjectGridArchive.apply(grid.id, in: project.id, workspace: workspace, undoManager: undoManager)
            return
        }
        request(.archive)
    }

    private func toggleTab() {
        let hiding = !hidden
        hiddenTabs = ProjectGridTabsVisibility.tabToggled(grid.id, in: project.id, stored: hiddenTabs)
        if hiding, shown { workspace.update { $0.activateGrid(nil, in: project.id) } }
    }

    private func request(_ action: ProjectGridManager.Action) {
        finish(.confirmed(action.encoded(grid.id)))
    }
}
