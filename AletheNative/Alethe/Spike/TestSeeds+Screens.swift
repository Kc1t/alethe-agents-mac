#if DEBUG
import AletheModel
import Foundation

extension TestSeeds {
    static let screenFixtures: [String: @Sendable (String, inout WorkspaceDocument) -> Void] = [
        "home": seedHomeFixture,
        "screensGrid1": { _, doc in seedScreenGrid(panes: 1, into: &doc) },
        "screensGrid4": { _, doc in seedScreenGrid(panes: 4, into: &doc) },
        "screensGrid6": { _, doc in seedScreenGrid(panes: 6, into: &doc) }
    ]

    private static func seedHomeFixture(_ name: String, into doc: inout WorkspaceDocument) {
        let agents = [["claude", "codex"], ["codex", "claude", "shell"], ["claude"], ["opencode", "shell"], []]
        let names = ["loja-web", "api-pagamentos", "app-mobile", "site-institucional", "painel-admin"]
        let hoursAgo = [0.1, 2, 7, 26, 0]
        for index in names.indices {
            let project = doc.addProject(name: names[index], folder: "/private/tmp", color: .purple)
            for agent in agents[index] {
                guard let pane = doc.addPane(to: project, tab: PaneTab(agent: agent)) else { continue }
                let stamp = (Date().timeIntervalSince1970 - hoursAgo[index] * 3600) * 1000
                doc.updatePane(pane) { $0.lastUsedAt = stamp }
            }
            doc.close(project)
        }
        doc.workspace.selectedProjectID = nil
    }

    private static func seedScreenGrid(panes count: Int, into doc: inout WorkspaceDocument) {
        let project = doc.addProject(name: "screens", folder: "/private/tmp", color: .blue)
        let panes = (1...count).compactMap {
            doc.addPane(to: project, tab: PaneTab(agent: "shell", title: "shell \($0)"))
        }
        doc.setGridLayout(.auto(panes.map(\.rawValue)), for: project)
    }
}
#endif
