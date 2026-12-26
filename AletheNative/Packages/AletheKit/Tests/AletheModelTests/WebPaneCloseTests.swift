@testable import AletheModel
import Foundation
import Testing

@Suite struct WebPaneCloseTests {
    private struct Sample {
        var doc: WorkspaceDocument
        var project: ProjectID
        var panes: [PaneID]
    }

    private func sample(panes count: Int) -> Sample {
        var doc = WorkspaceDocument()
        let project = doc.addProject(name: "A", folder: "/a")
        let panes = (0..<count).compactMap { _ in doc.addPane(to: project, tab: PaneTab(agent: "shell")) }
        doc.startClean()
        doc.workspace.tabs = []
        doc.workspace.history = []
        doc.workspace.historyIndex = -1
        doc.workspace.openProjectIDs = [project]
        return Sample(doc: doc, project: project, panes: panes)
    }

    @Test func closingClosesTheFocusedPaneNotTheFirst() {
        var fixture = sample(panes: 3)
        fixture.doc.workspace.focusedPaneID = fixture.panes[1]
        let result = fixture.doc.closeFocusedWebPane()
        #expect(result?.closed == fixture.panes[1])
        #expect(fixture.doc.pane(fixture.panes[0]) != nil)
        #expect(fixture.doc.pane(fixture.panes[1]) == nil)
    }

    @Test func focusGoesToThePaneThatSlidIntoTheSlot() {
        var fixture = sample(panes: 3)
        fixture.doc.workspace.focusedPaneID = fixture.panes[1]
        fixture.doc.closeFocusedWebPane()
        #expect(fixture.doc.workspace.focusedPaneID == fixture.panes[2])
    }

    @Test func closingTheLastSlotFocusesThePaneBeforeIt() {
        var fixture = sample(panes: 3)
        fixture.doc.workspace.focusedPaneID = fixture.panes[2]
        fixture.doc.closeFocusedWebPane()
        #expect(fixture.doc.workspace.focusedPaneID == fixture.panes[1])
    }

    @Test func disabledAndContentPanesAreSkipped() {
        var fixture = sample(panes: 3)
        fixture.doc.updatePane(fixture.panes[2]) { $0.disabled = true }
        fixture.doc.addPane(to: fixture.project, content: .markdown(path: "/a/README.md"))
        fixture.doc.workspace.focusedPaneID = fixture.panes[1]
        let result = fixture.doc.closeFocusedWebPane()
        #expect(result?.focused == fixture.panes[0])
        #expect(fixture.doc.workspace.focusedPaneID == fixture.panes[0])
    }

    @Test func neighbourComesFromAnotherOpenProjectWhenNoneIsLeft() {
        var fixture = sample(panes: 1)
        let other = fixture.doc.addProject(name: "B", folder: "/b")
        let otherPane = fixture.doc.addPane(to: other, tab: PaneTab(agent: "shell"))
        fixture.doc.workspace.openProjectIDs = [fixture.project, other]
        fixture.doc.workspace.focusedPaneID = fixture.panes[0]
        let result = fixture.doc.closeFocusedWebPane()
        #expect(result?.focused == otherPane)
        #expect(fixture.doc.workspace.focusedPaneID == otherPane)
    }

    @Test func collapsedAndBackgroundProjectsDoNotTakeFocus() {
        var fixture = sample(panes: 1)
        let collapsed = fixture.doc.addProject(name: "B", folder: "/b")
        let hiddenPane = fixture.doc.addPane(to: collapsed, tab: PaneTab(agent: "shell"))
        let shown = fixture.doc.addProject(name: "C", folder: "/c")
        let shownPane = fixture.doc.addPane(to: shown, tab: PaneTab(agent: "shell"))
        fixture.doc.workspace.openProjectIDs = [fixture.project, collapsed, shown]
        fixture.doc.workspace.collapsedProjectIDs = [collapsed]
        fixture.doc.workspace.focusedPaneID = fixture.panes[0]
        let result = fixture.doc.closeFocusedWebPane()
        #expect(result?.focused == shownPane)
        #expect(result?.focused != hiddenPane)
    }

    @Test func nothingIsClosedWithoutAFocusedPaneOnScreen() {
        var fixture = sample(panes: 2)
        fixture.doc.workspace.focusedPaneID = nil
        #expect(fixture.doc.closeFocusedWebPane() == nil)
        fixture.doc.workspace.focusedPaneID = fixture.panes[0]
        fixture.doc.workspace.openProjectIDs = []
        #expect(fixture.doc.closeFocusedWebPane() == nil)
        #expect(fixture.doc.project(fixture.project)?.panes.count == 2)
    }

    @Test func nearestFirstWalksOutwardBeforeThenAfter() {
        #expect(WorkspaceDocument.nearestFirst(5, around: 2) == [2, 1, 3, 0, 4])
        #expect(WorkspaceDocument.nearestFirst(3, around: 7) == [2, 1, 0])
        #expect(WorkspaceDocument.nearestFirst(0, around: 0).isEmpty)
    }
}
