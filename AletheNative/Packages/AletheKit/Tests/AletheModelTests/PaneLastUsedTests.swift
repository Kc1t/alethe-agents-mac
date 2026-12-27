@testable import AletheModel
import Foundation
import Testing

@Suite struct PaneLastUsedTests {
    @Test func focusingAPaneRecordsWhenItWasLastUsedInMilliseconds() throws {
        var doc = WorkspaceDocument()
        let project = doc.addProject(name: "A", folder: "/a")
        let newPane = doc.addPane(to: project, tab: PaneTab(agent: "shell"))
        let pane = try #require(newPane)
        #expect(doc.pane(pane)?.pane.lastUsedAt == nil)
        doc.focusWebPane(pane, at: Date(timeIntervalSince1970: 1_700_000_000.25))
        #expect(doc.pane(pane)?.pane.lastUsedAt == 1_700_000_000_250)
    }

    @Test func usingAPaneAgainWithinThirtySecondsKeepsTheEarlierStamp() throws {
        var doc = WorkspaceDocument()
        let project = doc.addProject(name: "A", folder: "/a")
        let newPane = doc.addPane(to: project, tab: PaneTab(agent: "shell"))
        let pane = try #require(newPane)
        doc.markPaneUsed(pane, at: Date(timeIntervalSince1970: 1_700_000_000))
        doc.markPaneUsed(pane, at: Date(timeIntervalSince1970: 1_700_000_029))
        #expect(doc.pane(pane)?.pane.lastUsedAt == 1_700_000_000_000)
        doc.markPaneUsed(pane, at: Date(timeIntervalSince1970: 1_700_000_030))
        #expect(doc.pane(pane)?.pane.lastUsedAt == 1_700_000_030_000)
    }

    @Test func comingBackToAPaneAfterAnotherOneStampsItAgain() throws {
        var doc = WorkspaceDocument()
        let project = doc.addProject(name: "A", folder: "/a")
        let newFirst = doc.addPane(to: project, tab: PaneTab(agent: "shell"))
        let first = try #require(newFirst)
        let newSecond = doc.addPane(to: project, tab: PaneTab(agent: "shell"))
        let second = try #require(newSecond)
        doc.markPaneUsed(first, at: Date(timeIntervalSince1970: 1_700_000_000))
        doc.markPaneUsed(second, at: Date(timeIntervalSince1970: 1_700_000_005))
        doc.markPaneUsed(first, at: Date(timeIntervalSince1970: 1_700_000_010))
        #expect(doc.pane(first)?.pane.lastUsedAt == 1_700_000_010_000)
    }

    @Test func lastUsedAtRoundTripsAndStaysOptional() throws {
        var pane = Pane(tabs: [PaneTab(agent: "shell")])
        let empty = String(data: try JSONEncoder().encode(pane), encoding: .utf8) ?? ""
        #expect(!empty.contains("lastUsedAt"))
        pane.lastUsedAt = 1_766_700_000_000
        let decoded = try JSONDecoder().decode(Pane.self, from: try JSONEncoder().encode(pane))
        #expect(decoded.lastUsedAt == 1_766_700_000_000)
        #expect(decoded == pane)
    }
}
