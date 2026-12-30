@testable import AletheModel
import Foundation
import Testing

@Suite struct PaneMinimizeTests {
    private struct Fixture {
        var doc: WorkspaceDocument
        let project: ProjectID
        let panes: [PaneID]

        init() throws {
            var doc = WorkspaceDocument()
            let project = doc.addProject(name: "A", folder: "/a")
            var made: [PaneID] = []
            for title in ["one", "two", "three"] {
                let made0 = doc.addPane(to: project, tab: PaneTab(agent: "shell", title: title))
                made.append(try #require(made0))
            }
            self.doc = doc
            self.project = project
            panes = made
        }
    }

    @Test func minimizingLeavesTheGridKeepsThePaneAndFocusesTheNextOne() throws {
        var fixture = try Fixture()
        let project = fixture.project, panes = fixture.panes
        fixture.doc.workspace.focusedPaneID = panes[1]
        let next = fixture.doc.minimizePane(panes[1])
        #expect(fixture.doc.project(project)?.panes.count == 3)
        #expect(fixture.doc.project(project)?.visiblePanes.map(\.id) == [panes[0], panes[2]])
        #expect(next == panes[2])
        #expect(fixture.doc.workspace.focusedPaneID == panes[2])
        #expect(fixture.doc.minimizedPaneIDs == [panes[1]])
    }

    @Test func focusingFromTheSidebarBringsItBack() throws {
        var fixture = try Fixture()
        let project = fixture.project, panes = fixture.panes
        fixture.doc.minimizePane(panes[2])
        fixture.doc.focusWebPane(panes[2])
        #expect(fixture.doc.project(project)?.visiblePanes.map(\.id) == panes)
        #expect(fixture.doc.pane(panes[2])?.pane.minimized == nil)
        #expect(fixture.doc.workspace.focusedPaneID == panes[2])
    }

    @Test func openingTheProjectDoesNotBringAMinimizedPaneBack() throws {
        var fixture = try Fixture()
        let project = fixture.project, panes = fixture.panes
        fixture.doc.minimizePane(panes[0])
        fixture.doc.workspace.openProjectIDs = []
        fixture.doc.openInTab(project)
        #expect(fixture.doc.workspace.focusedPaneID == panes[1])
        #expect(fixture.doc.pane(panes[0])?.pane.isMinimized == true)
    }

    @Test func aMinimizedPaneLeavesItsGroup() throws {
        var fixture = try Fixture()
        let project = fixture.project, panes = fixture.panes
        fixture.doc.updateProject(project) { $0.groupPanes([panes[0], panes[1]], kind: "orchestration") }
        fixture.doc.minimizePane(panes[1])
        #expect(fixture.doc.project(project)?.paneGroups?.isEmpty ?? true)
    }

    @Test func minimizedRoundTripsAndStaysOptional() throws {
        var fixture = try Fixture()
        let panes = fixture.panes
        let plain = String(data: try JSONEncoder().encode(fixture.doc), encoding: .utf8) ?? ""
        #expect(!plain.contains("minimized"))
        fixture.doc.minimizePane(panes[0])
        let decoded = try JSONDecoder().decode(WorkspaceDocument.self, from: JSONEncoder().encode(fixture.doc))
        #expect(decoded == fixture.doc)
        #expect(decoded.pane(panes[0])?.pane.isMinimized == true)
    }

    @Test func aChatPaneLeavesTheGridAndComesBackButAFileDoesNot() throws {
        var fixture = try Fixture()
        let project = fixture.project
        let addedChat = fixture.doc.addPane(to: project, content: .chat(conversationId: "c1"))
        let addedFile = fixture.doc.addPane(to: project, content: .markdown(path: "/a/readme.md"))
        let chat = try #require(addedChat), file = try #require(addedFile)
        fixture.doc.minimizePane(chat)
        fixture.doc.minimizePane(file)
        #expect(fixture.doc.minimizedPaneIDs == [chat])
        fixture.doc.focusWebPane(chat)
        #expect(fixture.doc.minimizedPaneIDs.isEmpty)
        #expect(fixture.doc.workspace.focusedPaneID == chat)
    }
}
