import AletheDesign
import AletheModel
import AlethePluginKit
import SwiftUI

extension LeftSidebar {
    var cleanToolbar: some View {
        VStack(spacing: 0) {
            HStack(spacing: metrics.size(2)) {
                cleanTab("projects", title: "leftSidebar.projects", icon: WebIcon("folder"))
                cleanTab("files", title: "rightSidebar.files", icon: WebIcon("doc", lucide: "files"))
                cleanTab("git", title: "menu.git.control", icon: WebIcon("arrow.triangle.branch"))
                ForEach(pluginTabs, id: \.id) { tab in
                    cleanTab(tab.id, title: PluginViewRegistry.title(for: tab), icon: WebIcon(tab.symbol))
                }
                cleanTab("agents", title: "agents.title", icon: WebIcon(Self.agentsSymbol)) { environment.showAgents() }
                    .overlay(alignment: .topTrailing) { SidebarAgentsBadge() }
                Spacer(minLength: 0)
                cleanAction("leftSidebar.search", icon: WebIcon("magnifyingglass"), id: "leftSidebar.search") {
                    environment.editorRequest = .findJump
                }
                cleanAction("sidebar.menu.newProject", icon: WebIcon("plus"), side: 15, creates: true,
                            id: "sidebar.newProject") { environment.editorRequest = .newProject(.ungrouped) }
                cleanAction("sidebar.menu.preferences", icon: WebIcon("gearshape"), id: "leftSidebar.preferences") {
                    openSettings()
                }
            }
            .padding(.horizontal, metrics.size(8))
            .frame(height: metrics.size(36))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("leftSidebar.navigation"))
            SidebarNewAgentButton(project: selectedProject?.id)
        }
        .disabled(environment.workspace == nil)
    }

    private func cleanTab(_ id: String, title: LocalizedStringKey, icon: WebIcon,
                          onSelect: @escaping () -> Void = {}) -> some View {
        let active = effectiveTab == id && !environment.showingHome
        return Button {
            selectedTab = id
            environment.showingHome = false
            onSelect()
        } label: { Label { Text(title) } icon: { icon.webProfileSized(14) } }
        .buttonStyle(SidebarCleanToolStyle(active: active))
        .help(Text(title))
        .accessibilityIdentifier("leftSidebar.tab.\(id)")
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func cleanAction(_ title: LocalizedStringKey, icon: WebIcon, side: CGFloat = 14, creates: Bool = false,
                             id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label { Text(title) } icon: { icon.webProfileSized(side) } }
            .buttonStyle(SidebarCleanToolStyle(creates: creates))
            .help(Text(title))
            .accessibilityIdentifier(id)
    }
}

private struct SidebarNewAgentButton: View {
    let project: ProjectID?
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var hovering = false

    var body: some View {
        Button {
            environment.editorRequest = project.map { .newTerminal($0) } ?? .newProject(.ungrouped)
        } label: {
            HStack(spacing: metrics.size(10)) {
                WebIcon("terminal").webProfileSized(14)
                    .foregroundStyle(theme[hovering ? .fgMuted : .fgFaint])
                Text("sidebar.menu.newAgent").font(metrics.font(size: 13)).lineLimit(1)
                Spacer(minLength: 0)
                Text(verbatim: "⌘T").font(metrics.font(size: 10)).foregroundStyle(theme[.fgFaint])
            }
            .foregroundStyle(theme[.fg])
            .padding(.horizontal, metrics.size(10))
            .frame(height: metrics.size(30))
            .background(theme[.panelHover].opacity(hovering ? 1 : 0),
                        in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .padding(.horizontal, metrics.size(8))
        .padding(.top, metrics.size(4))
        .accessibilityIdentifier("leftSidebar.newAgent")
    }
}

private struct SidebarCleanToolStyle: ButtonStyle {
    var active = false
    var creates = false

    func makeBody(configuration: Configuration) -> some View {
        SidebarCleanToolBody(configuration: configuration, active: active, creates: creates)
    }
}

private struct SidebarCleanToolBody: View {
    let configuration: ButtonStyleConfiguration
    let active: Bool
    let creates: Bool
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    var body: some View {
        configuration.label
            .labelStyle(.iconOnly)
            .foregroundStyle(theme[hovering && creates ? .accent : active || hovering ? .fg : .fgFaint])
            .frame(width: metrics.size(24), height: metrics.size(24))
            .background(theme[.panelHover].opacity(active || hovering ? 1 : 0),
                        in: RoundedRectangle(cornerRadius: metrics.size(4)))
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.5)
            .onHover { hovering = $0 && enabled }
    }
}
