import AletheDesign
import AletheModel
import SwiftUI

struct SidebarProjectPanes: View {
    let project: Project
    let actions: SidebarActions
    @AppStorage("sidebar.web.collapsedGrids") private var collapsedGrids = ""
    @AppStorage(ProjectGridTabsVisibility.key) private var shownGridTabs = ""
    @Environment(\.metrics) private var metrics

    var body: some View {
        if project.openGrids.isEmpty {
            rows(project.panes(in: nil))
        } else {
            if metrics.style == .clean && !ProjectGridTabsVisibility.isShown(project.id, in: shownGridTabs) {
                rows(project.panes(in: nil))
            } else {
                section(nil, name: String(localized: "projectGrid.main"))
            }
            ForEach(project.openGrids) { grid in section(grid.id, name: grid.name) }
        }
        if !project.archivedGrids.isEmpty { SidebarArchivedGrids(project: project, actions: actions) }
    }

    @ViewBuilder private func section(_ grid: ProjectGridID?, name: String) -> some View {
        let panes = project.panes(in: grid)
        let key = collapseKey(grid)
        let expanded = !collapsedKeys.contains(key)
        SidebarGridHeader(project: project, grid: grid, name: name, count: panes.count, isExpanded: expanded,
                          actions: actions) { toggle(key) }
        if expanded { rows(panes).padding(.leading, metrics.size(metrics.style == .clean ? 12 : 0)) }
    }

    private func rows(_ panes: [Pane]) -> some View {
        ForEach(panes) { pane in
            if !pane.content.isUnknown, let tab = pane.activeTab {
                SidebarTerminalRow(tab: tab, project: project, actions: actions)
                    .id(pane.id)
            } else if !pane.content.isTerminal {
                SidebarFileRow(pane: pane, project: project, actions: actions)
            }
        }
    }

    private var collapsedKeys: Set<String> {
        Set(collapsedGrids.split(separator: "|").map(String.init))
    }

    private func collapseKey(_ grid: ProjectGridID?) -> String {
        "\(project.id.rawValue):\(grid?.rawValue ?? "main")"
    }

    private func toggle(_ key: String) {
        var keys = collapsedKeys
        if keys.remove(key) == nil { keys.insert(key) }
        collapsedGrids = keys.sorted().joined(separator: "|")
    }
}

private struct SidebarGridHeader: View {
    let project: Project
    let grid: ProjectGridID?
    let name: String
    let count: Int
    let isExpanded: Bool
    let actions: SidebarActions
    let onToggle: () -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @Environment(\.sidebarDropGeometry) private var dropGeometry
    @State private var hovering = false
    @State private var menuOpen = false
    @State private var dropToken = UUID()
    @AppStorage(ProjectGridTabsVisibility.key) private var shownGridTabs = ""

    private var isShown: Bool {
        project.shownGridID == grid && actions.workspace.document.workspace.openProjectIDs.contains(project.id)
    }

    private var clean: Bool { metrics.style == .clean }

    @ViewBuilder var body: some View {
        if clean { row(cleanHeader).padding(.leading, metrics.size(8)) } else { row(header) }
    }

    private var cleanHeader: some View {
        HStack(spacing: 0) {
            Button(action: onToggle) {
                WebIcon("chevron.down").webProfileSized(12)
                    .rotationEffect(.degrees(isExpanded ? 0 : -90))
                    .frame(width: metrics.size(22), height: metrics.size(24))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(isExpanded ? "sidebar.grid.collapse" : "sidebar.grid.expand"))
            .accessibilityIdentifier("sidebar.grid.toggle.\(identifier)")
            Button(action: show) {
                HStack(spacing: metrics.size(6)) {
                    WebIcon(isExpanded ? "folder.fill" : "folder").webProfileSized(12)
                    Text(verbatim: name).font(metrics.font(size: 12)).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(verbatim: String(count)).font(metrics.font(size: 10)).foregroundStyle(theme[.fgMuted])
                }
                .padding(.horizontal, metrics.size(4))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sidebar.grid.\(identifier)")
            .accessibilityAddTraits(isShown ? .isSelected : [])
            Button(action: newTerminal) {
                WebIcon("plus").webProfileSized(12)
                    .frame(width: metrics.size(22), height: metrics.size(24)).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(Text("projectGrid.web.newTerminalHere"))
            .accessibilityLabel(Text("projectGrid.web.newTerminalHere"))
            WebMenu { menu } label: {
                WebIcon("ellipsis").webProfileSized(12)
                    .frame(width: metrics.size(22), height: metrics.size(24)).contentShape(Rectangle())
            }
            .help(Text("sidebar.rowMenu"))
            .accessibilityLabel(Text("sidebar.rowMenu"))
        }
        .foregroundStyle(theme[isShown ? .fg : .fgMuted])
        .frame(height: metrics.size(28))
        .background(theme[isShown ? .bgSunken : .bgElevated].opacity(isShown || hovering || menuOpen ? 1 : 0),
                    in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
    }

    private var header: some View {
        HStack(spacing: metrics.size(9)) {
            Button(action: onToggle) {
                Image(systemName: "chevron.right")
                    .font(metrics.font(size: 8, weight: .semibold))
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: metrics.size(15), height: metrics.size(18))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(isExpanded ? "sidebar.grid.collapse" : "sidebar.grid.expand"))
            .accessibilityIdentifier("sidebar.grid.toggle.\(identifier)")
            Button(action: show) {
                HStack(spacing: metrics.size(5)) {
                    Text(verbatim: name).lineLimit(1)
                    Text(verbatim: String(count)).foregroundStyle(theme[.fgFaint].opacity(0.8))
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sidebar.grid.\(identifier)")
            .accessibilityAddTraits(isShown ? .isSelected : [])
            Button(action: newTerminal) {
                Image(systemName: "plus").font(metrics.font(size: 9, weight: .semibold))
                    .frame(width: metrics.size(16), height: metrics.size(16)).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(hovering ? 1 : 0)
            .help(Text("projectGrid.web.newTerminalHere"))
            .accessibilityLabel(Text("projectGrid.web.newTerminalHere"))
        }
        .font(metrics.font(size: 10.5, weight: .medium))
        .foregroundStyle(theme[isShown ? .fgMuted : .fgFaint])
        .padding(.leading, -metrics.size(12))
        .modifier(SidebarWebRow(kind: .terminal, menuOpen: menuOpen))
    }

    private func row(_ content: some View) -> some View {
        content
        .background {
            SidebarDropProbe(token: dropToken, target: .gridHeader(project.id, grid), geometry: dropGeometry,
                             unit: metrics.size(1))
        }
        .onHover { hovering = $0 }
        .webContextMenu { menu }
        .webMenuOwner($menuOpen)
        .animation(Motion.animation(Motion.quick, reduceMotion: metrics.reducesMotion), value: isExpanded)
    }

    private var identifier: String { grid?.rawValue ?? "main" }

    private var tabsShown: Bool { ProjectGridTabsVisibility.isShown(project.id, in: shownGridTabs) }

    @ViewBuilder private var menu: some View {
        SidebarMenuButton("projectGrid.web.newTerminalHere", symbol: "plus", action: newTerminal)
        SidebarMenuButton(tabsShown ? "projectGrid.web.tabsOff" : "projectGrid.web.tabsOn",
                          symbol: tabsShown ? "chevron.up" : "chevron.down") {
            shownGridTabs = ProjectGridTabsVisibility.toggled(project.id, in: shownGridTabs)
        }
        if let grid {
            WebMenuDivider()
            SidebarMenuButton("projectGrid.web.rename", symbol: "pencil") {
                ProjectGridPrompts.renameGrid(grid, in: project.id, workspace: actions.workspace,
                                         undoManager: actions.undoManager)
            }
            SidebarMenuButton("projectGrid.web.archive", symbol: "archivebox") {
                ProjectGridArchive.archive(grid, in: project.id, environment: environment, workspace: actions.workspace,
                                           undoManager: actions.undoManager)
            }
            SidebarMenuButton("projectGrid.web.delete", symbol: "trash", role: .destructive) {
                ProjectGridPrompts.deleteGrid(grid, in: project.id, workspace: actions.workspace,
                                         undoManager: actions.undoManager)
            }
        }
    }

    private func show() {
        actions.workspace.update { $0.activateGrid(grid, in: project.id) }
        environment.showingHome = false
    }

    private func newTerminal() {
        show()
        environment.editorRequest = .newTerminal(project.id)
    }
}
