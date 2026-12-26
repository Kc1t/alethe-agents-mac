import AletheDesign
import AletheModel
import SwiftUI

struct WebTitleBarSearch: View {
    let workspace: WorkspaceModel
    let undoManager: UndoManager?
    let close: () -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var query = ""
    @State private var cursor = 0
    @FocusState private var focused: Bool

    private struct Hit: Identifiable {
        let id: String
        let title: String
        let group: String
        let symbol: String
        var agent: String?
        var directory: String?
        var shortcut: String?
        var pluginID: String?
        var command: JumpCommand?
        var tab: TabID?
        var project: ProjectID?
    }

    private var hits: [Hit] {
        let all = commandHits + terminalHits + projectHits
        let byKey = Dictionary(all.map { ($0.candidate.key, $0.hit) }, uniquingKeysWith: { first, _ in first })
        return JumpRanking.rank(all.map(\.candidate), query: query).compactMap { byKey[$0.key] }
    }

    private struct Entry {
        let candidate: JumpCandidate
        let hit: Hit
    }

    private var commandHits: [Entry] {
        let group = String(localized: "findJump.command")
        let commands = JumpCommand.allCases.filter { $0.isAvailable(workspace.document) }.map { command in
            let shortcut = command == .newProject ? "⇧⌘P" : command == .newGroup ? "⇧⌘G" : command.shortcut
            let hit = Hit(id: "command:\(command.rawValue)", title: String(localized: command.title), group: group,
                          symbol: command.symbol, shortcut: shortcut, command: command)
            return Entry(candidate: JumpCandidate(kind: .command, key: hit.id, name: hit.title), hit: hit)
        }
        let contributions = environment.plugins?.contributions.commands ?? []
        let plugins = contributions.filter { $0.placement.contains(.findJump) }.map { plugin in
            let hit = Hit(id: "plugin:" + plugin.id, title: plugin.title, group: group, symbol: "command",
                          shortcut: plugin.keyEquivalent.map { "⌘" + $0.uppercased() }, pluginID: plugin.id)
            return Entry(candidate: JumpCandidate(kind: .command, key: hit.id, name: hit.title), hit: hit)
        }
        return commands + plugins
    }

    private var terminalHits: [Entry] {
        workspace.document.projects.flatMap { project in
            project.panes.filter { !project.isArchived($0) }.flatMap { pane in
                pane.tabs.map { tab in
                    let folder = tab.workingDirectory ?? project.folder
                    let hit = Hit(id: tab.id.rawValue, title: tab.title ?? AgentLabels.name(for: tab.agent),
                                  group: project.name, symbol: "terminal", agent: tab.agent, directory: folder,
                                  tab: tab.id)
                    return Entry(candidate: JumpCandidate(kind: .terminal, key: hit.id, name: hit.title,
                                                          context: project.name, extra: folder,
                                                          recency: pane.lastUsedAt ?? 0), hit: hit)
                }
            }
        }
    }

    private var projectHits: [Entry] {
        workspace.document.projects.filter { $0.hidden != true && $0.archived != true }.map { project in
            let hit = Hit(id: "project:" + project.id.rawValue, title: project.name,
                          group: String(localized: "findJump.project"), symbol: "folder", directory: project.folder,
                          project: project.id)
            let recency = project.panes.compactMap(\.lastUsedAt).max() ?? 0
            return Entry(candidate: JumpCandidate(kind: .project, key: hit.id, name: hit.title, recency: recency),
                         hit: hit)
        }
    }

    var body: some View {
        let results = hits
        WebTitleBarAnalytics(title: "titlebar.search.title", close: close) {
            VStack(spacing: metrics.size(12)) {
                TextField(text: $query) { Text("findJump.placeholder") }
                    .textFieldStyle(.plain).font(metrics.font(size: 14))
                    .padding(.horizontal, metrics.size(10)).frame(height: metrics.size(32))
                    .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
                    .overlay(RoundedRectangle(cornerRadius: metrics.radius(.md)).strokeBorder(theme[focused ? .accent :
                        .border], lineWidth: metrics.size(1)))
                    .focused($focused)
                    .onChange(of: query) { _, _ in cursor = 0 }
                    .onKeyPress(.downArrow) { cursor = min(cursor + 1, max(0, results.count - 1)); return .handled }
                    .onKeyPress(.upArrow) { cursor = max(0, cursor - 1); return .handled }
                    .onSubmit { if results.indices.contains(cursor) { jump(results[cursor]) } }
                    .accessibilityIdentifier("findJump.field")
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            if results.isEmpty {
                                Text("findJump.nothing").font(metrics.font(size: 13)).foregroundStyle(theme[.fgFaint])
                                    .padding(metrics.size(24)).frame(maxWidth: .infinity)
                            }
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, hit in
                                Button { jump(hit) } label: {
                                    HStack(spacing: metrics.size(10)) {
                                        if let agent = hit.agent, agent != "shell" {
                                            AgentLogo(agent: agent, size: 14)
                                        } else {
                                            Image(systemName: hit.symbol).resizable().scaledToFit()
                                                .frame(width: metrics.size(14), height: metrics.size(14))
                                        }
                                        Text(verbatim: hit.title).font(metrics.font(size: 13, weight: .medium)).lineLimit(1)
                                        Text(verbatim: "· \(hit.group)").font(metrics.font(size: 11)).foregroundStyle(theme[.fgMuted]).lineLimit(1)
                                        Spacer(minLength: 0)
                                        if let detail = hit.directory ?? hit.shortcut {
                                            Text(verbatim: detail).font(metrics.monoFont(size: 10))
                                                .foregroundStyle(theme[.fgFaint]).lineLimit(1).truncationMode(.head)
                                        }
                                    }
                                    .padding(.horizontal, metrics.size(10)).padding(.vertical, metrics.size(8))
                                    .background(theme[.accentFaint].opacity(index == cursor ? 1 : 0),
                                        in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain).onHover { if $0 { cursor = index } }
                                .accessibilityAddTraits(index == cursor ? [.isSelected] : [])
                                .accessibilityIdentifier("findJump.row.\(hit.title)")
                                .id(index)
                            }
                        }
                    }
                    .frame(height: min(metrics.size(320), metrics.size(CGFloat(max(1, results.count)) * 34)))
                    .onChange(of: cursor) { _, value in proxy.scrollTo(value) }
                }
            }
        }
        .onAppear { focused = true }
        .accessibilityIdentifier("findJump")
    }

    private func jump(_ hit: Hit) {
        environment.editorRequest = nil
        if let tab = hit.tab {
            workspace.update { document in
                guard let pane = document.paneHolding(tab)?.pane else { return }
                document.focusWebPane(pane.id)
                document.activateTab(tab)
            }
            environment.showingHome = false
        } else if let project = hit.project {
            workspace.update { $0.openWebProject(project) }
            environment.showingHome = false
        } else if let id = hit.pluginID {
            environment.performPluginCommand(id)
        } else if let command = hit.command {
            command.run(environment: environment, undoManager: undoManager)
        }
    }
}
