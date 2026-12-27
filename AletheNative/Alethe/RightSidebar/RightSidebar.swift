import AletheDesign
import AletheGitControl
import AletheModel
import AlethePluginKit
import AletheRemote
import AletheTodos
import SwiftUI

private struct TabStripState: Equatable {
    var offset: CGFloat = 0
    var content: CGFloat = 0
    var visible: CGFloat = 0
    var canBack: Bool { offset > 1 }
    var canForward: Bool { content - visible - offset > 1 }
}

struct RightSidebar: View {
    @Environment(AppEnvironment.self) private var environment

    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var droppedMarkdown: [URL] = []
    @State private var tabScroll = ScrollPosition()
    @State private var tabStrip = TabStripState()

    private var nativeContributions: [SidebarTabContribution] {
        let plugins = environment.plugins.map {
            $0.viewPlacements.arranged($0.contributions.sidebarTabs).right
        } ?? []
        return [DocsView.tab]
            + (environment.gsdSync.isAvailable(in: selectedProject) ? [GSDSyncView.tab] : [])
            + plugins.filter { $0.viewID != TodosPlugin.viewID && $0.viewID != FilesView.tabID }
            + (environment.features.isOn(.mcp) ? [McpPanel.tab] : [])
            + (environment.features.isOn(.prs) ? [PullRequestsView.tab] : [])
            + [AgentsView.tab, QueueView.tab]
            + plugins.filter { $0.viewID == TodosPlugin.viewID }
            + (environment.extensions?.sidebarTabs ?? [])
    }

    private var tabs: [SidebarTabContribution] {
        guard metrics.isWebInterface else { return nativeContributions }
        let native = nativeContributions
        let known = [McpPanel.tabID, PullRequestsView.tabID, AgentsView.tabID, QueueView.tabID]
        return native.filter { !known.contains($0.viewID) }
            + known.flatMap { id in native.filter { $0.viewID == id } }
            + [SidebarTabContribution(id: "plugins", title: "Plugins", symbol: "square.3.layers.3d", side: .right, viewID: "plugins")]
    }

    private var selectedProject: Project? {
        environment.workspace.flatMap { model in
            model.document.workspace.selectedProjectID.flatMap(model.document.project)
        }
    }

    private var selected: SidebarTabContribution? {
        tabs.first { $0.id == environment.rightSidebarTab } ?? tabs.first
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if metrics.isWebInterface { webTabs } else { nativeTabs }
            }
            .dropDestination(for: URL.self) { urls, _ in
                let markdown = urls.filter { $0.isFileURL && ["md", "markdown"].contains($0.pathExtension.lowercased()) }
                guard !markdown.isEmpty else { return false }
                droppedMarkdown = markdown
                environment.rightSidebarTab = DocsView.tabID
                return true
            }
            if let selected {
                ZStack {
                    DocsView(droppedFiles: $droppedMarkdown).opacity(selected.viewID == DocsView.tabID ? 1 : 0)
                        .allowsHitTesting(selected.viewID == DocsView.tabID)
                        .accessibilityHidden(selected.viewID != DocsView.tabID)
                    if selected.viewID != DocsView.tabID {
                        PluginViewRegistry.view(for: selected.viewID)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView("rightSidebar.empty", systemImage: "sidebar.right")
            }
        }
        .background(metrics.isWebInterface ? theme[.bg] : .clear)
    }

    private var nativeTabs: some View {
        HStack(spacing: metrics.space(.xs)) {
            ScrollView(.horizontal) {
                Picker("rightSidebar.tabs", selection: selection) {
                    ForEach(tabs, id: \.id) { tab in
                        Label(PluginViewRegistry.title(for: tab), systemImage: tab.symbol).tag(Optional(tab.id))
                    }
                }
                .pickerStyle(.segmented)
                .labelStyle(.iconOnly)
                .labelsHidden()
                .accessibilityIdentifier("rightSidebar.tabs")
            }
            if selected?.viewID == McpPanel.tabID {
                ContentPaneButton(symbol: "arrow.up.left.and.arrow.down.right", label: "rightSidebar.maximize", id: "rightSidebar.maximize")
                {
                    environment.editorRequest = .mcpManager(McpManagerRoute())
                }
            }
            ContentPaneButton(symbol: "sidebar.right", label: "rightSidebar.close", id: "rightSidebar.close") {
                environment.rightSidebarVisible = false
            }
            .padding(.trailing, metrics.space(.xs))
        }
    }

    private var tabCarousel: some View {
        HStack(spacing: metrics.size(2)) {
            if tabStrip.canBack { carouselChevron("chevron.left") { pageTabs(-1) } }
            ScrollView(.horizontal) {
                HStack(spacing: metrics.size(4)) {
                    ForEach(tabs, id: \.id) { tab in
                        Button {
                            environment.rightSidebarTab = tab.id
                        } label: {
                            Label { Text(PluginViewRegistry.title(for: tab)) } icon: {
                                WebIcon(webSymbol(tab))
                                    .resizable().scaledToFit()
                                    .frame(width: metrics.size(14), height: metrics.size(14))
                            }
                        }
                        .buttonStyle(AletheAnimatedRightSidebarTabStyle(selected: selected?.id == tab.id))
                        .help(Text(webTitle(tab)))
                        .accessibilityAddTraits(selected?.id == tab.id ? .isSelected : [])
                        .id(tab.id)
                    }
                }
            }
            .scrollIndicators(.never)
            .scrollPosition($tabScroll)
            .onScrollGeometryChange(for: TabStripState.self) { geo in
                TabStripState(offset: geo.contentOffset.x, content: geo.contentSize.width, visible: geo.visibleRect.width)
            } action: { _, state in tabStrip = state }
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: metrics.size(26))
            .onChange(of: selected?.id) { _, id in
                guard let id else { return }
                withAnimation(.easeOut(duration: 0.2)) { tabScroll.scrollTo(id: id) }
            }
            .accessibilityIdentifier("rightSidebar.tabs")
            if tabStrip.canForward { carouselChevron("chevron.right") { pageTabs(1) } }
        }
    }

    private func carouselChevron(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: metrics.size(9), weight: .semibold))
                .foregroundStyle(theme[.fgFaint])
                .frame(width: metrics.size(12), height: metrics.size(22))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHidden(true)
    }

    private func pageTabs(_ direction: CGFloat) {
        let step = max(tabStrip.visible * 0.7, metrics.size(60))
        let target = min(max(0, tabStrip.offset + direction * step), max(0, tabStrip.content - tabStrip.visible))
        withAnimation(.easeOut(duration: 0.2)) { tabScroll.scrollTo(x: target) }
    }

    private var webTabs: some View {
        HStack(spacing: metrics.size(4)) {
            tabCarousel
            Spacer(minLength: 0)
            if selected?.viewID == McpPanel.tabID {
                Button {
                    environment.editorRequest = .mcpManager(McpManagerRoute())
                } label: {
                    Label { Text("rightSidebar.maximize") } icon: {
                        WebIcon("arrow.up.left.and.arrow.down.right")
                            .resizable().scaledToFit()
                            .frame(width: metrics.size(14), height: metrics.size(14))
                    }
                }
                .buttonStyle(AletheAnimatedRightSidebarTabStyle())
                .help(Text("rightSidebar.web.mcpExpand"))
                .accessibilityIdentifier("rightSidebar.maximize")
            }
            theme[.border].frame(width: metrics.size(1), height: metrics.size(14))
            Button { environment.rightSidebarVisible = false } label: {
                Label { Text("rightSidebar.close") } icon: {
                    WebIcon("sidebar.right", lucide: "panel-right-close").webProfileSized(14)
                }
            }
            .buttonStyle(AletheAnimatedRightSidebarTabStyle())
            .help(Text("rightSidebar.close"))
            .accessibilityIdentifier("rightSidebar.close")
        }
        .padding(.horizontal, metrics.size(10))
        .padding(.vertical, metrics.size(4))
        .frame(height: metrics.size(34))
        .overlay(alignment: .bottom) { Rectangle().fill(theme[.border]).frame(height: metrics.size(1)) }
    }

    private func webTitle(_ tab: SidebarTabContribution) -> LocalizedStringKey {
        if case PullRequestsView.tabID = tab.viewID {
            "rightSidebar.web.prs"
        } else if case "jev" = tab.viewID {
            "rightSidebar.web.jevHistory"
        } else {
            PluginViewRegistry.title(for: tab)
        }
    }

    private func webSymbol(_ tab: SidebarTabContribution) -> String {
        if case AgentsView.tabID = tab.viewID {
            "bot"
        } else if case McpPanel.tabID = tab.viewID {
            "powerplug"
        } else if case "plugins" = tab.viewID {
            "blocks"
        } else if case GSDSyncView.tabID = tab.viewID {
            "sparkles"
        } else {
            tab.symbol
        }
    }

    private var selection: Binding<String?> {
        Binding { selected?.id } set: { environment.rightSidebarTab = $0 }
    }
}

struct WebSidebarHeader<Content: View>: View {
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    var trailing: CGFloat = 10
    @ViewBuilder var content: Content
    var body: some View {
        HStack(spacing: metrics.size(7)) { content }
            .font(metrics.font(size: 12, weight: 650))
            .foregroundStyle(theme[.fg])
            .padding(.leading, metrics.size(12))
            .padding(.trailing, metrics.size(trailing))
            .frame(height: metrics.size(38))
            .overlay(alignment: .bottom) { Rectangle().fill(theme[.border]).frame(height: metrics.size(1)) }
    }
}

struct WebSidebarEmpty: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey? = nil
    var symbol = "doc.text"
    var boxed = false
    var iconSize: CGFloat = 20
    var minimumHeight: CGFloat? = nil
    var gap: CGFloat? = nil
    var centeredInPanel = true
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    var body: some View {
        VStack(spacing: metrics.size(gap ?? (boxed ? 7 : 8))) {
            WebIcon(symbol)
                .resizable().scaledToFit()
                .frame(width: metrics.size(iconSize), height: metrics.size(iconSize))
                .foregroundStyle(theme[boxed ? .fgFaint : .fgMuted])
                .frame(width: boxed ? metrics.size(38) : nil, height: boxed ? metrics.size(38) : nil)
                .background(theme[.bgElevated].opacity(boxed ? 1 : 0), in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
                .overlay {
                    if boxed { RoundedRectangle(cornerRadius: metrics.radius(.md)).strokeBorder(theme[.border],
                        lineWidth: metrics.size(1)) }
                }
                .padding(.bottom, boxed ? metrics.size(3) : 0)
            Text(title).font(metrics.font(size: 12, weight: .bold)).foregroundStyle(theme[.fg])
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            if let detail {
                Text(detail).font(metrics.font(size: 11))
                    .multilineTextAlignment(.center).lineSpacing(metrics.size(2))
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: metrics.size(boxed ? 210 : 240))
            }
        }
        .foregroundStyle(theme[.fgMuted])
        .padding(metrics.size(24))
        .frame(maxWidth: .infinity, minHeight: metrics.size(minimumHeight ?? (boxed ? 220 : 180)),
            maxHeight: centeredInPanel ? .infinity : nil)
    }
}

struct NativeVoiceHistoryPanel: View {
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: metrics.size(7)) {
                WebIcon("mic").resizable().scaledToFit()
                    .frame(width: metrics.size(15), height: metrics.size(15))
                Text("rightSidebar.jev").font(metrics.font(size: 14, weight: .medium)).lineLimit(1)
                Spacer(minLength: 0)
                Button {} label: {
                    Label("rightSidebar.jev.clear", systemImage: "trash").font(metrics.font(size: 14))
                }
                .buttonStyle(AletheSidebarUtilityStyle())
                .disabled(true).help(Text("rightSidebar.jev.clear"))
                .accessibilityIdentifier("jev.clear")
            }
            .foregroundStyle(theme[.fg]).padding(.horizontal, metrics.size(10))
            .frame(height: metrics.size(44))
            .overlay(alignment: .bottom) { Rectangle().fill(theme[.border]).frame(height: metrics.size(1)) }
            ScrollView {
                WebSidebarEmpty(title: "rightSidebar.jev.empty", detail: "rightSidebar.jev.unavailable",
                                symbol: "mic", boxed: true, iconSize: 18, centeredInPanel: false)
            }.padding(metrics.size(10))
        }
        .accessibilityIdentifier("jev.panel")
    }
}
