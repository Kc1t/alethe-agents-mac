@testable import AletheModel
import Foundation
import Testing

@Suite struct AppearancePreviewModelTests {
    @Test func mirrorsTheSidebarOrderWithGroupsProjectsAndSessions() throws {
        var doc = WorkspaceDocument()
        let group = doc.addGroup(name: "Verzel")
        let grouped = doc.addProject(name: "Dev Elite", folder: "/dev", in: .group(group))
        let loose = doc.addProject(name: "Alethe", folder: "/alethe")
        doc.addPane(to: grouped, tab: PaneTab(agent: "codex", title: "Fix login"))
        doc.addPane(to: loose, tab: PaneTab(agent: "claude", title: "Sidebar order"))
        doc.place(.project(loose), in: nil, before: .group(group))
        let preview = doc.appearancePreview()
        #expect(preview.rows.map { "\($0.kind.rawValue):\($0.name):\($0.depth)" } == [
            "project:Alethe:0", "session:Sidebar order:1", "group:Verzel:0", "project:Dev Elite:1",
            "session:Fix login:2",
        ])
        #expect(preview.tabs.map(\.name) == ["Alethe", "Dev Elite"])
        #expect(preview.focus == AppearancePreviewFocus(project: "Alethe", session: "Sidebar order", agent: "claude"))
    }

    @Test func fallsBackToASampleWhenEveryProjectIsArchived() {
        var doc = WorkspaceDocument()
        let project = doc.addProject(name: "Old", folder: "/old")
        doc.updateProject(project) { $0.archived = true }
        #expect(doc.appearancePreview().tabs.first?.name == "my-app")
    }
}
