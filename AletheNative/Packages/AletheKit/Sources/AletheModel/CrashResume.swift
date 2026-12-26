import Foundation

public struct WorkingAgentRef: Codable, Hashable, Sendable {
    public var projectId: String
    public var terminalId: String
    public var tabId: String

    public init(projectId: String, terminalId: String, tabId: String) {
        self.projectId = projectId
        self.terminalId = terminalId
        self.tabId = tabId
    }

    public var tab: TabID { TabID(rawValue: tabId) }
}

public enum CrashResume {
    public static func workingAgents(in document: WorkspaceDocument, working: Set<TabID>) -> [WorkingAgentRef] {
        document.projects.flatMap { project in
            project.panes.flatMap { pane in
                pane.tabs.filter { working.contains($0.id) && isResumable($0) }.map { tab in
                    WorkingAgentRef(projectId: project.id.rawValue, terminalId: pane.id.rawValue,
                                    tabId: tab.id.rawValue)
                }
            }
        }
    }

    public static func offerable(_ refs: [WorkingAgentRef], in document: WorkspaceDocument) -> [WorkingAgentRef] {
        var seen = Set<String>()
        return refs.filter { ref in
            guard !seen.contains(ref.tabId), let holder = document.paneHolding(ref.tab),
                  holder.project.id.rawValue == ref.projectId,
                  let tab = holder.pane.tabs.first(where: { $0.id == ref.tab }), isResumable(tab) else { return false }
            return seen.insert(ref.tabId).inserted
        }
    }

    static func isResumable(_ tab: PaneTab) -> Bool {
        tab.agent != "shell" && tab.sessionID?.isEmpty == false
    }
}

public struct WorkingAgentsFile: Sendable {
    public static let name = "working-agents.json"

    public let url: URL
    private var written: [WorkingAgentRef]?

    public init(folder: URL) {
        url = folder.appending(path: Self.name)
    }

    public mutating func take() -> [WorkingAgentRef] {
        defer {
            try? FileManager.default.removeItem(at: url)
            written = []
        }
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([WorkingAgentRef].self, from: data)) ?? []
    }

    public mutating func record(_ refs: [WorkingAgentRef]) {
        guard refs != written else { return }
        if refs.isEmpty {
            try? FileManager.default.removeItem(at: url)
        } else {
            let folder = url.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            guard (try? JSONEncoder().encode(refs).write(to: url, options: .atomic)) != nil else { return }
        }
        written = refs
    }
}
