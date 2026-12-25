#if DEBUG
import AletheModel
import Foundation

extension TestSeeds {
    static let screenFixtures: [String: @Sendable (String, inout WorkspaceDocument) -> Void] = [
        "screensGrid1": { _, doc in seedScreenGrid(panes: 1, into: &doc) },
        "screensGrid4": { _, doc in seedScreenGrid(panes: 4, into: &doc) },
        "screensGrid6": { _, doc in seedScreenGrid(panes: 6, into: &doc) }
    ]

    private static func seedScreenGrid(panes count: Int, into doc: inout WorkspaceDocument) {
        let project = doc.addProject(name: "screens", folder: "/private/tmp", color: .blue)
        let panes = (1...count).compactMap {
            doc.addPane(to: project, tab: PaneTab(agent: "shell", title: "shell \($0)"))
        }
        doc.setGridLayout(.auto(panes.map(\.rawValue)), for: project)
    }
}
#endif
