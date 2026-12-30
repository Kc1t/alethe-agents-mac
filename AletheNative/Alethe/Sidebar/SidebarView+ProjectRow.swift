import AletheAgents
import AletheDesign
import AletheGit
import AletheGitControl
import AletheModel
import AppKit
import SwiftUI

struct ProjectRow: View {
    @AppStorage("sidebar.web.collapsedProjects") private var collapsedProjects = "[]"
    let project: Project
    let actions: SidebarActions
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var merges = ProjectMergeWatcher()

    var body: some View {
        let tabs = project.panes.flatMap(\.tabs)
        let planning = environment.gsdSync.sessions(of: project.id)
        Group {
            if !metrics.isWebInterface && tabs.isEmpty && merges.sessions.isEmpty && planning.isEmpty {
                ProjectRowLabel(project: project, actions: actions)
            } else {
                SidebarDisclosure(isGroup: false, item: .project(project.id),
                                  collapsible: !project.panes.isEmpty, isExpanded: metrics.isWebInterface ? Binding(
                    get: { !SidebarProjectVisibility.contains(collapsedProjects, project: project.id, profile: environment.profileID) },
                    set: { collapsedProjects = SidebarProjectVisibility.setting(collapsedProjects, project: project.id,
                        profile: environment.profileID, enabled: !$0)
                    }
                ) : nil) {
                    if metrics.isWebInterface {
                        SidebarProjectPanes(project: project, actions: actions)
                    } else {
                        ForEach(tabs) { tab in
                            SidebarTerminalRow(tab: tab, project: project, actions: actions)
                        }
                    }
                    ForEach(merges.sessions) { session in
                        SidebarMergePanel(session: session, project: project)
                    }
                    ForEach(planning) { session in
                        SidebarPlanningStatus(session: session)
                    }
                } label: {
                    ProjectRowLabel(project: project, actions: actions)
                }
            }
        }
        .modifier(SidebarNativeDragSource(payload: SidebarDrag.payload(project.id)))
        .task(id: project.folder) {
            await merges.watch(folder: URL(filePath: project.folder, directoryHint: .isDirectory), projectID: project.id)
        }
    }
}

private struct ProjectRowLabel: View {
    @AppStorage("sidebar.web.collapsedProjects") private var collapsedProjects = "[]"
    @AppStorage("sidebar.web.collapsedGrids") private var collapsedGrids = ""
    let project: Project
    let actions: SidebarActions
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var hovering = false
    @State private var menuOpen = false
    @State private var dropTarget = false
    @State private var dropInside = false

    private var clean: Bool { metrics.isWebInterface && metrics.style == .clean }

    private func rename(_ name: String) {
        actions.workspace.update(undoManager: actions.undoManager, actionName: String(localized: "sidebar.rename")) {
            $0.updateProject(project.id) { $0.name = name }
        }
    }

    private func expandIfClean() {
        guard clean else { return }
        collapsedProjects = SidebarProjectVisibility.setting(collapsedProjects, project: project.id,
            profile: environment.profileID, enabled: false)
    }

    var body: some View {
        let hovering = hovering || menuOpen
        let doc = actions.workspace.document
        let dimmed = doc.isProjectDisabled(project.id) || doc.isSuspended(project.id)
        let selected = doc.workspace.selectedProjectID == project.id
        let working = project.panes.flatMap(\.tabs).contains { environment.terminals.activity[$0.id] == .working }
        let hiddenWork = SidebarHiddenWork.panes(of: project, projectCollapsed: SidebarProjectVisibility.contains(
            collapsedProjects, project: project.id, profile: environment.profileID), collapsedGrids: collapsedGrids)
            .flatMap(\.tabs).contains { environment.terminals.activity[$0.id] == .working }
        return Label {
            HStack(spacing: metrics.isWebInterface ? metrics.size(9) : metrics.space(.xs)) {
                SidebarRowName(item: .project(project.id), name: project.name, apply: rename) {
                    Text(verbatim: project.name)
                        .font(metrics.font(size: 12.5,
                            weight: selected && (!metrics.isWebInterface || metrics.style == .normal)
                                ? .medium : .regular))
                        .foregroundStyle(theme[dimmed ? .textTertiary
                            : clean && project.panes.isEmpty ? .fgMuted : .textPrimary])
                        .lineLimit(metrics.isWebInterface ? 1 : nil)
                        .frame(maxWidth: metrics.isWebInterface ? .infinity : nil, alignment: .leading)
                }
                if working && !metrics.isWebInterface {
                    AletheActivitySpinner()
                        .accessibilityLabel(Text("agentStatus.working"))
                }
                if !project.panes.isEmpty && project.panes.allSatisfy(\.isDisabled) {
                    WebIcon(metrics.isWebInterface ? "pause" : "pause.circle")
                        .webProfileSized(metrics.isWebInterface ? 11 : 14)
                        .modifier(SidebarSymbolAppearance(size: 11))
                        .foregroundStyle(theme[metrics.isWebInterface ? .fgFaint : .statusDisabled])
                        .accessibilityLabel(Text("sidebar.disableProject"))
                }
                if !metrics.isWebInterface { Spacer(minLength: metrics.space(.xxs)) }
                Button { environment.editorRequest = .newTerminal(project.id) } label: {
                    Label { Text("terminal.new") } icon: { WebIcon("plus")
                        .webProfileSized(metrics.isWebInterface ? (metrics.style == .clean ? 12 : 15) : 14)
                    }
                        .modifier(SidebarSymbolAppearance(size: metrics.style == .clean ? 12 : 15))
                }
                .buttonStyle(AletheIconButtonStyle(side: 20))
                .help(Text("terminal.new"))
                .opacity(hovering || (metrics.isWebInterface && !clean && project.panes.isEmpty) ? 1 : 0)
                if metrics.isWebInterface {
                    SidebarRowEndSlot(active: hiddenWork, hovering: hovering) {
                        if hiddenWork {
                            AletheSidebarSizeSpinner()
                                .accessibilityLabel(Text("agentStatus.working"))
                        }
                    } action: {
                        WebMenu { ProjectContextMenu(project: project, actions: actions) } label: {
                            Label { Text("sidebar.rowMenu") } icon: { WebIcon("ellipsis")
                                .webProfileSized(metrics.style == .clean ? 13 : 14)
                            }
                        }
                        .menuIndicator(.hidden)
                        .menuStyle(.borderlessButton)
                        .modifier(SidebarMenuAppearance(size: metrics.style == .clean ? 13 : 14))
                        .fixedSize()
                        .help(Text("sidebar.rowMenu"))
                    }
                } else {
                    Menu { ProjectContextMenu(project: project, actions: actions) } label: {
                        Label { Text("sidebar.rowMenu") } icon: { WebIcon("ellipsis").webProfileSized(14) }
                    }
                    .menuIndicator(.hidden)
                    .menuStyle(.borderlessButton)
                    .modifier(SidebarMenuAppearance())
                    .fixedSize()
                    .frame(width: metrics.isWebInterface ? metrics.size(hovering ? 20 : working ? 16 : 0) : nil)
                    .help(Text("sidebar.rowMenu"))
                    .opacity(hovering ? 1 : 0)
                    .overlay {
                        if metrics.isWebInterface && working && !hovering {
                            AletheActivitySpinner()
                                .accessibilityLabel(Text("agentStatus.working"))
                                .allowsHitTesting(false)
                        }
                    }
                }
            }
        } icon: {
            if metrics.isWebInterface {
                SidebarCoverImage(source: project.iconUrl ?? "", side: metrics.style == .normal ? 16 : 15) {
                    WebIcon("folder").webProfileSized(metrics.style == .clean ? 13 : 16)
                        .foregroundStyle(theme[clean ? .fgMuted : project.color.token])
                }
                .saturation(dimmed ? 0 : 1)
                .opacity(dimmed ? 0.6 : 1)
            } else {
                AletheMonogram(name: project.name, color: theme[project.color.token])
                    .opacity(dimmed ? 0.6 : 1)
            }
        }
        .modifier(SidebarLabelAppearance(isGroup: false, iconSize: 16))
        .modifier(SidebarWebRow(kind: .project, menuOpen: menuOpen))
        .modifier(SidebarWebClick(single: {
            expandIfClean()
            actions.workspace.update { $0.openWebProject(project.id) }
            environment.showingHome = false
        }))
        .modifier(SidebarRowKeys {
            expandIfClean()
            actions.workspace.update { $0.openWebProject(project.id) }
            environment.showingHome = false
        })
        .onHover { self.hovering = $0 }
        .tag(SidebarItem.project(project.id))
        .help(Text(verbatim: [project.description, project.folder].compactMap(\.self).joined(separator: "\n\n")))
        .modifier(SidebarProjectRowDrop(project: project.id, actions: actions,
                                        targeted: $dropTarget, inside: $dropInside))
        .modifier(SidebarWebDragSource(payload: SidebarDrag.payload(project.id), name: project.name))
        .webContextMenu { ProjectContextMenu(project: project, actions: actions) }
        .webMenuOwner($menuOpen)
        .accessibilityIdentifier("sidebar.project.\(project.name)")
    }
}
