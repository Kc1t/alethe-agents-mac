import AletheAgents
import AletheDesign
import AletheGit
import AletheGitControl
import AletheModel
import AppKit
import SwiftUI

struct GroupRow: View {
    @AppStorage(SidebarProjectVisibility.archivedGroupsKey) private var archivedGroups = "[]"
    @AppStorage(SidebarProjectVisibility.revealKey) private var revealHidden = false

    let group: ProjectGroup
    let actions: SidebarActions
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    private func groupArchived(_ id: GroupID) -> Bool {
        SidebarProjectVisibility.contains(archivedGroups, project: ProjectID(rawValue: id.rawValue), profile: environment.profileID)
    }

    var body: some View {
        let doc = actions.workspace.document
        let projectIDs = group.projectIDs.filter {
            !metrics.isWebInterface || SidebarProjectVisibility.visible(doc.project($0), reveal: revealHidden)
        }
        let webChildren = metrics.isWebInterface ? doc.sidebarChildren(of: group.id).filter { child in
            if case .group(let id) = child {
                return !SidebarProjectVisibility.containsGroup(archivedGroups, group: id, profile: environment.profileID)
            } else if case .project(let id) = child {
                return SidebarProjectVisibility.visible(doc.project(id), reveal: revealHidden)
            }
            preconditionFailure("Unexpected case")
        } : []
        SidebarDisclosure(isGroup: true, item: .group(group.id),
                          firstRootGroup: doc.sidebarChildren(of: nil).first == .group(group.id), isExpanded: Binding {
            !group.isCollapsed
                          } set: { expanded in
            actions.setCollapsed(group.id, !expanded)
        }) {
            if projectIDs.isEmpty && doc.childGroups(of: group.id).isEmpty {
                if metrics.isWebInterface {
                    SidebarWebGroupEmpty()
                        .modifier(SidebarWebDrop(target: .groupBody(group.id), actions: actions))
                } else {
                    Text("sidebar.group.empty")
                        .font(metrics.font(.caption))
                        .foregroundStyle(theme[.fgFaint])
                }
            }
            if metrics.isWebInterface {
                ForEach(webChildren, id: \.self) { child in
                    if case .group(let id) = child {
                        if let nested = doc.group(id) { GroupRow(group: nested, actions: actions) }
                    } else if case .project(let id) = child {
                        if let project = doc.project(id) { ProjectRow(project: project, actions: actions) }
                    }
                }
            } else {
                ForEach(doc.childGroups(of: group.id)) { child in
                    GroupRow(group: child, actions: actions)
                }
                .onInsert(of: [.plainText]) { index, providers in
                    SidebarDrag.load(providers) { actions.insertGroup($0, under: group.id, at: index) }
                }
                ForEach(projectIDs, id: \.self) { id in
                    if let project = doc.project(id) {
                        ProjectRow(project: project, actions: actions)
                    }
                }
                .onMove { source, destination in actions.reorder(in: .group(group.id), from: source, to: destination, visibleIDs: nil) }
                .onInsert(of: [.plainText]) { index, providers in
                    SidebarDrag.load(providers) { actions.insert($0, into: .group(group.id), at: index) }
                }
            }
        } label: {
            GroupRowLabel(group: group, actions: actions)
        }
        .modifier(SidebarWebGroupRegion(group: group.id))
        .modifier(SidebarNativeDragSource(payload: SidebarDrag.payload(group.id)))
    }
}

private struct GroupRowLabel: View {
    let group: ProjectGroup
    let actions: SidebarActions
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var hovering = false
    @State private var menuOpen = false
    @State private var dropTarget = false

    private var clean: Bool { metrics.isWebInterface && metrics.style == .clean }

    private func rename(_ name: String) { actions.workspace.update { $0.updateGroup(group.id) { $0.name = name } } }

    var body: some View {
        let doc = actions.workspace.document
        let hovering = hovering || menuOpen
    Label {
        HStack(spacing: metrics.isWebInterface ? metrics.size(8) : metrics.space(.s)) {
            if metrics.isWebInterface, !clean, let icon = group.iconUrl, !icon.isEmpty {
                SidebarCoverImage(source: icon, side: 16) {
                    WebIcon("folder").webProfileSized(16)
                        .foregroundStyle(theme[group.color?.token ?? .fgFaint])
                }
                .saturation(group.suspended == true ? 0 : 1)
                .opacity(group.suspended == true ? 0.6 : 1)
            }
            SidebarRowName(item: .group(group.id), name: group.name, apply: rename) {
                Text(verbatim: group.name)
                    .font(metrics.font(size: clean ? 12.5 : 11, weight: clean ? .semibold : .regular))
                    .tracking(clean ? 0 : metrics.size(11) * 0.04)
                    .foregroundStyle(theme[group.suspended == true ? .textQuaternary
                        : clean ? (hovering ? .fg : .fgMuted) : .fgFaint])
                    .lineLimit(1)
            }
            .layoutPriority(1)
            if group.suspended == true {
                WebIcon(metrics.isWebInterface ? "pause" : "pause.circle.fill")
                    .webProfileSized(metrics.isWebInterface ? 10 : 14)
                    .modifier(SidebarSymbolAppearance(size: 10))
                    .foregroundStyle(theme[metrics.isWebInterface ? .fgFaint : .statusDisabled])
                    .help(Text("sidebar.suspended"))
                    .accessibilityLabel(Text("sidebar.suspended"))
            }
            Rectangle()
                .fill(theme[.border])
                .frame(height: metrics.size(1))
                .frame(maxWidth: .infinity)
                .opacity(clean ? 0 : 1)
            Button { environment.editorRequest = .newProject(.group(group.id)) } label: {
                Label { Text("sidebar.newProjectHere") } icon: { WebIcon("plus").webProfileSized(14) }
                    .modifier(SidebarSymbolAppearance(size: 14))
            }
            .buttonStyle(AletheIconButtonStyle(side: metrics.isWebInterface && !clean ? 18 : 20))
            .help(Text("sidebar.newProjectHere"))
            .opacity(hovering ? 1 : 0)
            if clean {
                WebMenu { GroupContextMenu(group: group, actions: actions) } label: {
                    Label { Text("sidebar.rowMenu") } icon: { WebIcon("ellipsis").webProfileSized(14) }
                }
                .modifier(SidebarMenuAppearance())
                .fixedSize()
                .frame(width: metrics.size(20))
                .help(Text("sidebar.rowMenu"))
                .opacity(hovering ? 1 : 0)
            }
        }
    } icon: {
        if clean {
            WebIcon("square.3.layers.3d").webProfileSized(14)
                .foregroundStyle(theme[.fgMuted])
        } else if metrics.isWebInterface {
            EmptyView()
        } else if let color = group.color {
            AletheMonogram(name: group.name, color: theme[color.token], side: 14)
        } else {
            WebIcon("folder").webProfileSized(14)
                .foregroundStyle(theme[.fgFaint])
        }
    }
    .modifier(SidebarLabelAppearance(isGroup: true))
    .modifier(SidebarWebGroupOpen {
        actions.openGroup(group.id, adding: false, web: metrics.isWebInterface)
        environment.showingHome = false
    })
    .modifier(SidebarRowKeys { actions.setCollapsed(group.id, !group.isCollapsed) })
    .modifier(SidebarWebRow(kind: .group,
        first: doc.childGroups(of: metrics.style == .clean ? group.parentID : nil).first?.id == group.id,
        menuOpen: menuOpen))
    .modifier(SidebarGroupRowDrop(target: group.id, actions: actions, targeted: $dropTarget))
    .modifier(SidebarWebDragSource(payload: SidebarDrag.payload(group.id), name: group.name))
    .onHover { self.hovering = $0 }
    .webContextMenu { GroupContextMenu(group: group, actions: actions) }
    .webMenuOwner($menuOpen)
    .accessibilityIdentifier("sidebar.group.\(group.name)")
    }
}
