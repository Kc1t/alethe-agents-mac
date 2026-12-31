import AletheAgents
import AletheChat
import AletheDesign
import AletheModel
import SwiftUI

struct HomeContinue: View {
    let workspace: WorkspaceModel
    let installed: [AgentKind]
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    private var projects: [Project] {
        let recent = workspace.document.recentProjectIDs(limit: workspace.document.projects.count)
            .compactMap(workspace.document.project)
        let entries = recent.map { project in
            HomeProjectOrder.Entry(id: project.id, status: status(project),
                                   lastUsed: project.panes.compactMap(\.lastUsedAt).max())
        }
        return HomeProjectOrder.sorted(entries).compactMap { workspace.document.project($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(4)) {
            if projects.isEmpty { HomeEmptyProjects() } else { header }
            ForEach(projects.prefix(4)) { project in row(project) }
            if projects.count == 1, let project = projects.first,
               project.panes.flatMap(\.tabs).allSatisfy({ $0.agent == "shell" }), chats(project).isEmpty {
                Button { environment.editorRequest = .newProject(.ungrouped) } label: {
                    HStack(spacing: metrics.size(13)) {
                        HomeTile(vacant: true) { Image(systemName: "plus") }
                        Text("workspace.webEmpty.newProject").foregroundStyle(theme[.fgMuted])
                        Spacer(minLength: 0)
                    }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).padding(.horizontal, metrics.size(10)).frame(height: metrics.size(58))
            }
        }
    }

    private var header: some View {
        HStack {
            Text("home.continue").foregroundStyle(theme[.fgFaint])
            Spacer()
            if projects.count > 4 {
                Button { environment.showingHome = false } label: {
                    Text(String(format: String(localized: "home.allProjects"), projects.count))
                }.buttonStyle(.plain)
            }
        }.font(metrics.font(size: 13)).padding(.horizontal, metrics.size(10))
    }

    private func chats(_ project: Project) -> [ChatSessionSnapshot] {
        project.panes.compactMap { pane in
            guard case .chat(let id) = pane.content else { return nil }
            return environment.contentPanes.chats.snapshots[id]
        }
    }

    private func status(_ project: Project) -> HomeProjectOrder.Status {
        if chats(project).contains(where: { !$0.approvals.isEmpty }) { return .waiting }
        if working(project) { return .working }
        if project.panes.flatMap(\.tabs).contains(where: { environment.terminals.activity[$0.id] == .done }) {
            return .finished
        }
        return .idle
    }

    private func working(_ project: Project) -> Bool {
        chats(project).contains(where: \.isRunning) || project.panes.flatMap(\.tabs).contains {
            environment.terminals.activity[$0.id] == .working
        }
    }

    private func row(_ project: Project) -> some View {
        let tabs = project.panes.sorted { ($0.lastUsedAt ?? 0) > ($1.lastUsedAt ?? 0) }
            .flatMap(\.tabs).filter { $0.agent != "shell" }
        let snapshot = chats(project).first { !$0.approvals.isEmpty } ?? chats(project).first
        let agent = snapshot?.conversation.agent.rawValue ?? tabs.first?.agent
        return HStack(spacing: metrics.size(12)) {
            Button { open(project) } label: {
                HStack(spacing: metrics.size(13)) {
                    HomeTile(vacant: agent == nil) {
                        if let agent { AgentLogo(agent: agent, size: 20) } else { Image(systemName: "folder") }
                    }
                    VStack(alignment: .leading, spacing: metrics.size(3)) {
                        Text(verbatim: project.name).font(metrics.font(size: 14, weight: .medium))
                        HStack(spacing: metrics.size(8)) {
                            mark(project)
                            Text(verbatim: detail(project, snapshot: snapshot))
                                .font(metrics.font(size: 12)).foregroundStyle(theme[.fgFaint]).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            companions(project, tabs: tabs, snapshot: snapshot)
            if status(project) == .waiting {
                Button("home.continue.view") { openWaiting(project) }
                    .buttonStyle(AletheButtonStyle(size: .small))
            }
        }.padding(.horizontal, metrics.size(10)).frame(height: metrics.size(58))
    }

    @ViewBuilder private func companions(_ project: Project, tabs: [PaneTab],
                                         snapshot: ChatSessionSnapshot?) -> some View {
            ForEach(Array(tabs.dropFirst().prefix(3)), id: \.id) { tab in
                Button {
                    workspace.update { document in
                        document.openInTab(project.id)
                        if let found = document.paneHolding(tab.id) { document.focusWebPane(found.pane.id) }
                        document.activateTab(tab.id)
                    }
                    environment.showingHome = false
                } label: { AgentLogo(agent: tab.agent, size: 16) }
                .buttonStyle(.plain).accessibilityLabel(Text(verbatim: AgentLabels.name(for: tab.agent)))
            }
            if tabs.count > 4 { Text(verbatim: "+\(tabs.count - 4)").font(metrics.font(size: 11)) }
            if tabs.isEmpty && snapshot == nil {
                ForEach(installed.prefix(3), id: \.self) { kind in
                    Button { start(kind, project: project) } label: { AgentLogo(agent: kind.rawValue, size: 20) }
                        .buttonStyle(.plain).accessibilityLabel(Text(verbatim: AgentLabels.name(for: kind.rawValue)))
                }
            }
    }

    @ViewBuilder private func mark(_ project: Project) -> some View {
        if status(project) == .waiting { AletheMatrixMark(.waiting) } else if working(project) {
            AletheSidebarSizeSpinner()
        } else { AletheMatrixMark(status(project) == .finished ? .finished : .idle) }
    }

    private func detail(_ project: Project, snapshot: ChatSessionSnapshot?) -> String {
        if let approval = snapshot?.approvals.first {
            return String(format: String(localized: "home.status.waiting"),
                          AgentLabels.name(for: approval.agent.rawValue), approval.detail)
        }
        if let running = chats(project).first(where: \.isRunning) {
            return HomeStatusText.working(running.conversation.agent.rawValue,
                                          since: running.live.thinkingSince.map(HomeStatusText.date))
        }
        let tabs = project.panes.flatMap(\.tabs)
        if let tab = tabs.first(where: { environment.terminals.activity[$0.id] == .working }) {
            return HomeStatusText.working(tab.agent, since: environment.terminals.activityChangedAt[tab.id])
        }
        if let tab = tabs.first(where: { environment.terminals.activity[$0.id] == .done }) {
            return HomeStatusText.finished(tab.agent, at: environment.terminals.activityChangedAt[tab.id])
        }
        if !tabs.isEmpty, let stamp = project.panes.compactMap(\.lastUsedAt).max() {
            return String(format: String(localized: "home.status.opened"),
                          HomeStatusText.ago(HomeStatusText.date(stamp)))
        }
        return String(localized: "home.continue.idle")
    }

    private func start(_ agent: AgentKind, project: Project) {
        workspace.update {
            $0.openInTab(project.id)
            $0.addPane(to: project.id, tab: PaneTab(agent: agent.rawValue, workingDirectory: project.folder))
        }
        environment.showingHome = false
    }

    private func openWaiting(_ project: Project) {
        let pane = project.panes.first { pane in
            guard case .chat(let id) = pane.content else { return false }
            return environment.contentPanes.chats.snapshots[id]?.approvals.isEmpty == false
        }
        workspace.update {
            $0.openInTab(project.id)
            if let pane { $0.focusWebPane(pane.id) }
        }
        environment.showingHome = false
    }

    private func open(_ project: Project) {
        workspace.update { $0.openInTab(project.id) }
        environment.showingHome = false
    }
}
