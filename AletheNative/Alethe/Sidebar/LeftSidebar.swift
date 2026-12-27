import AletheDesign
import AletheGitControl
import AletheModel
import AlethePluginKit
import SwiftUI

struct LeftSidebar: View {
    @Environment(AppEnvironment.self) var environment
    @Environment(\.theme) var theme
    @Environment(\.metrics) var metrics
    @Environment(\.openSettings) var openSettings
    @SceneStorage("main.leftSidebarTab") var selectedTab = "projects"

    static let agentsSymbol = "bubble.left.and.bubble.right"

    var pluginTabs: [SidebarTabContribution] {
        guard let plugins = environment.plugins else { return [] }
        return plugins.viewPlacements.arranged(plugins.contributions.sidebarTabs).left
    }

    var selectedProject: Project? {
        environment.workspace.flatMap { model in
            model.document.workspace.selectedProjectID.flatMap(model.document.project)
        }
    }

    var effectiveTab: String {
        let known = ["files", "agents"] + (metrics.isWebInterface ? ["git"] : []) + pluginTabs.map(\.id)
        return known.contains(selectedTab) ? selectedTab : "projects"
    }

    @ViewBuilder var body: some View {
        if metrics.isWebInterface { webBody } else { nativeBody }
    }

    private var nativeBody: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal) {
                HStack(spacing: metrics.space(.xxs)) {
                    Button { environment.toggleHome() } label: {
                        Label { Text("leftSidebar.home") } icon: { WebIcon("house").webProfileSized(14) }
                    }
                    .buttonStyle(.plain)
                    .font(metrics.font(.caption))
                    .padding(metrics.space(.s))
                    .aletheRowBackground(isSelected: environment.showingHome)
                    .help(Text("leftSidebar.home"))
                    .accessibilityIdentifier("leftSidebar.home")
                    tabButton("projects", title: "leftSidebar.projects", symbol: "square.grid.3x3")
                    tabButton("agents", title: "agents.title", symbol: Self.agentsSymbol) { environment.showAgents() }
                        .overlay(alignment: .topTrailing) { SidebarAgentsBadge() }
                    tabButton("files", title: "rightSidebar.files", symbol: "folder")
                    ForEach(pluginTabs, id: \.id) { tab in
                        tabButton(tab.id, title: PluginViewRegistry.title(for: tab), symbol: tab.symbol)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .padding(metrics.space(.s))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("leftSidebar.navigation"))

            Button { environment.editorRequest = .findJump } label: {
                Label { Text("leftSidebar.search") } icon: { WebIcon("magnifyingglass").webProfileSized(14) }
                    .font(metrics.font(.body))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(metrics.space(.s))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme[.fgMuted])
            .disabled(environment.workspace == nil)
            .accessibilityIdentifier("leftSidebar.search")
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            footer
        }
        .font(metrics.font(.body))
        .foregroundStyle(theme[.fg])
    }

    private var webBody: some View {
        VStack(spacing: 0) {
            if metrics.style == .clean { cleanToolbar } else { webNavigation }
            if let id = environment.inspectedPaneID, let workspace = environment.workspace,
               let (project, pane) = workspace.document.pane(id) {
                ScrollView { TerminalInspector(workspace: workspace, pane: pane, project: project) }
                    .webScrollStyle()
                    .frame(maxHeight: metrics.size(420))
            }
            webContent
                .modifier(SidebarPanelMotion(identity: effectiveTab))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme[.bg])
            webFooter
                .contextMenu {
                    Button("layoutDesigner.web.workspaceTitle") { environment.editorRequest = .layoutDesigner(.workspace) }
                        .accessibilityIdentifier("layoutDesigner.workspace")
                }
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
        }
        .foregroundStyle(theme[.fg])
        .background(theme[.bg])
        .onChange(of: environment.showingHome) { _, showing in
            if showing { selectedTab = "projects" }
        }
        .onAppear { if environment.showingHome { selectedTab = "projects" } }
    }

    private var webNavigation: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal) {
                HStack(spacing: metrics.size(4)) {
                    Button { selectedTab = "projects"; environment.showingHome = true } label: {
                        Label { Text("leftSidebar.home") } icon: { WebIcon("house").webProfileSized(14) }
                    }
                    .buttonStyle(AletheSidebarMotionTabStyle(isSelected: environment.showingHome))
                    .help(Text("leftSidebar.home"))
                    .accessibilityIdentifier("leftSidebar.home")
                    webTab("projects", title: "leftSidebar.projects", symbol: "square.grid.3x3")
                    webTab("agents", title: "agents.title", symbol: Self.agentsSymbol) { environment.showAgents() }
                        .overlay(alignment: .topTrailing) { SidebarAgentsBadge() }
                    webTab("files", title: "rightSidebar.files", symbol: "folder")
                    webTab("git", title: "menu.git.control", symbol: "arrow.triangle.branch")
                    ForEach(pluginTabs, id: \.id) { tab in
                        webTab(tab.id, title: PluginViewRegistry.title(for: tab), symbol: tab.symbol)
                    }
                }
                .padding(.horizontal, metrics.size(10))
            }
            .scrollIndicators(.hidden)
            .frame(height: metrics.size(34))
            .overlay(alignment: .bottom) { rule }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("leftSidebar.navigation"))
            Button { environment.editorRequest = .findJump } label: {
                HStack(spacing: metrics.size(10)) {
                    WebIcon("magnifyingglass").webProfileSized(15)
                        .font(metrics.font(size: 15))
                        .foregroundStyle(theme[.textTertiary])
                    Text("leftSidebar.search").font(metrics.font(size: 13, weight: .medium))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(AletheSidebarSearchStyle())
            .disabled(environment.workspace == nil)
            .accessibilityIdentifier("leftSidebar.search")
            .help(Text("leftSidebar.search"))
            .padding(.horizontal, metrics.size(8))
            .frame(height: metrics.size(40))
            .overlay(alignment: .bottom) { rule }
        }
    }

    var rule: some View {
        Rectangle().fill(theme[.border]).frame(height: metrics.size(1))
    }

    private func webTab(_ id: String, title: LocalizedStringKey, symbol: String,
                        onSelect: @escaping () -> Void = {}) -> some View {
        Button {
            selectedTab = id
            if metrics.style == .clean { environment.showingHome = false }
            onSelect()
        } label: { Label { Text(title) } icon: { WebIcon(symbol).webProfileSized(14) } }
        .buttonStyle(AletheSidebarMotionTabStyle(isSelected: effectiveTab == id && !environment.showingHome))
        .help(Text(title))
        .accessibilityIdentifier("leftSidebar.tab.\(id)")
        .accessibilityAddTraits(effectiveTab == id && !environment.showingHome ? .isSelected : [])
    }

    @ViewBuilder private var webContent: some View {
        if effectiveTab == "git", let workspace = environment.workspace {
            GitControlSheet(workspace: workspace, undoManager: nil, projectID: selectedProject?.id, embedded: true)
                .id(selectedProject?.id)
        } else if effectiveTab == "files" {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: metrics.size(8)) {
                    AletheSectionLabel(Text("leftSidebar.explorer"))
                    Spacer(minLength: 0)
                    WebIcon("ellipsis").webProfileSized(14)
                        .font(metrics.font(size: 14))
                        .foregroundStyle(theme[.fgMuted])
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, metrics.size(12))
                .frame(height: metrics.size(34))
                .background(theme[.bg])
                .overlay(alignment: .bottom) { rule }
                if selectedProject != nil {
                    FilesView()
                        .scrollContentBackground(.hidden)
                        .background(theme[.bg])
                } else {
                    ScrollView { SidebarWebEmptyState() }
                }
            }
            .background(theme[.bg])
        } else { content }
    }

    private func tabButton(_ id: String, title: LocalizedStringKey, symbol: String,
                           onSelect: @escaping () -> Void = {}) -> some View {
        Button {
            selectedTab = id
            environment.showingHome = false
            onSelect()
        } label: {
            Label { Text(title) } icon: { WebIcon(symbol).webProfileSized(14) }
        }
        .buttonStyle(.plain)
        .font(metrics.font(.caption))
        .padding(metrics.space(.s))
        .aletheRowBackground(isSelected: effectiveTab == id)
        .help(Text(title))
        .accessibilityIdentifier("leftSidebar.tab.\(id)")
        .accessibilityAddTraits(effectiveTab == id ? .isSelected : [])
    }

    @ViewBuilder private var content: some View {
        if effectiveTab == "projects" {
            SidebarView()
        } else if effectiveTab == "agents" {
            SidebarAgents()
        } else if effectiveTab == "files" {
            VStack(alignment: .leading, spacing: 0) {
                AletheSectionLabel(Text("leftSidebar.explorer"))
                    .padding(metrics.space(.s))
                if selectedProject != nil {
                    FilesView()
                } else {
                    ContentUnavailableView {
                        Label { Text("leftSidebar.emptyTitle") } icon: {
                            WebIcon("folder.badge.plus").webProfileSized(14)
                        }
                    } description: {
                        Text("leftSidebar.emptyDescription")
                    } actions: {
                        Button("leftSidebar.emptyAction") { environment.editorRequest = .newProject(.ungrouped) }
                            .buttonStyle(AletheButtonStyle())
                            .disabled(environment.workspace == nil)
                    }
                }
            }
        } else if let tab = pluginTabs.first(where: { $0.id == effectiveTab }) {
            VStack(alignment: .leading, spacing: 0) {
                AletheSectionLabel(Text(PluginViewRegistry.title(for: tab)))
                    .padding(metrics.space(.s))
                PluginViewRegistry.view(for: tab.viewID)
            }
        }
    }
}
