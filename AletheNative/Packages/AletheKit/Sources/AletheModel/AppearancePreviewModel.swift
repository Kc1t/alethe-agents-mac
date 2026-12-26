import Foundation

public struct AppearancePreviewRow: Hashable, Sendable, Identifiable {
    public enum Kind: String, Hashable, Sendable {
        case group, project, session
    }

    public let kind: Kind
    public let key: String
    public let name: String
    public let depth: Int
    public var agent: String?
    public var color: ProjectColor?
    public var iconUrl: String?

    public var id: String { kind.rawValue + ":" + key }
}

public struct AppearancePreviewTab: Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public var color: ProjectColor?
    public var iconUrl: String?
}

public struct AppearancePreviewFocus: Hashable, Sendable {
    public let project: String
    public let session: String
    public let agent: String
}

public struct AppearancePreviewModel: Hashable, Sendable {
    public static let rowLimit = 9
    public static let sessionsPerProject = 2
    public static let tabLimit = 3

    public var rows: [AppearancePreviewRow]
    public var tabs: [AppearancePreviewTab]
    public var focus: AppearancePreviewFocus?

    public static let sample = AppearancePreviewModel(
        rows: [
            AppearancePreviewRow(kind: .project, key: "sample-app", name: "my-app", depth: 0),
            AppearancePreviewRow(kind: .session, key: "sample-claude", name: "claude", depth: 1, agent: "claude"),
            AppearancePreviewRow(kind: .session, key: "sample-shell", name: "shell", depth: 1, agent: "shell"),
            AppearancePreviewRow(kind: .project, key: "sample-api", name: "api", depth: 0),
            AppearancePreviewRow(kind: .session, key: "sample-codex", name: "codex", depth: 1, agent: "codex"),
        ],
        tabs: [AppearancePreviewTab(id: "sample-app", name: "my-app"),
               AppearancePreviewTab(id: "sample-api", name: "api")],
        focus: AppearancePreviewFocus(project: "my-app", session: "claude", agent: "claude"))
}

extension WorkspaceDocument {
    public func appearancePreview(hidingGroups hidden: Set<GroupID> = []) -> AppearancePreviewModel {
        let live = projects.filter { $0.archived != true && $0.hidden != true }
        guard !live.isEmpty else { return .sample }
        let byID = Dictionary(live.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var builder = PreviewBuilder()
        for child in sidebarChildren(of: nil) {
            if case .project(let id) = child, let project = byID[id] {
                builder.add(project, depth: 0)
            } else if case .group(let id) = child, !hidden.contains(id), let group = group(id) {
                builder.addGroup(group)
                for project in group.projectIDs.compactMap({ byID[$0] }) { builder.add(project, depth: 1) }
            }
        }
        let tabs = builder.ordered.prefix(AppearancePreviewModel.tabLimit).map {
            AppearancePreviewTab(id: $0.id.rawValue, name: $0.name, color: $0.color, iconUrl: $0.iconUrl)
        }
        return AppearancePreviewModel(rows: builder.rows, tabs: Array(tabs), focus: builder.focus)
    }
}

private struct PreviewBuilder {
    var rows: [AppearancePreviewRow] = []
    var ordered: [Project] = []
    var focus: AppearancePreviewFocus?

    private var full: Bool { rows.count >= AppearancePreviewModel.rowLimit }

    mutating func addGroup(_ group: ProjectGroup) {
        guard !full else { return }
        rows.append(AppearancePreviewRow(kind: .group, key: group.id.rawValue, name: group.name, depth: 0))
    }

    mutating func add(_ project: Project, depth: Int) {
        ordered.append(project)
        guard !full else { return }
        rows.append(AppearancePreviewRow(kind: .project, key: project.id.rawValue, name: project.name, depth: depth,
                                         color: project.color, iconUrl: project.iconUrl))
        let panes = project.panes.filter(\.content.isTerminal).prefix(AppearancePreviewModel.sessionsPerProject)
        for pane in panes {
            guard !full else { return }
            let agent = pane.activeTab?.agent ?? "shell"
            let name = pane.activeTab?.title ?? agent
            rows.append(AppearancePreviewRow(kind: .session, key: pane.id.rawValue, name: name, depth: depth + 1,
                                             agent: agent))
            if focus == nil { focus = AppearancePreviewFocus(project: project.name, session: name, agent: agent) }
        }
    }
}
