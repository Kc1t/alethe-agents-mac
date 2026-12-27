@testable import AletheModel
import Foundation
import Testing

@Suite struct SidebarPickTests {
    @Test func commandClickPicksAndUnpicksInOrder() {
        var pick = SidebarPick()
        let first = PaneID(rawValue: "one"), second = PaneID(rawValue: "two")
        pick.toggle(first)
        #expect(!pick.offersMenu(for: first))
        pick.toggle(second)
        #expect(pick.panes == [first, second])
        #expect(pick.offersMenu(for: second))
        pick.toggle(first)
        #expect(pick.panes == [second])
        pick.clear()
        #expect(pick.panes.isEmpty)
    }

    @Test func pickedTerminalsOpenTogetherInANewTabWithOnlyThem() throws {
        var doc = WorkspaceDocument()
        let api = doc.addProject(name: "api", folder: "/api")
        let web = doc.addProject(name: "web", folder: "/web")
        let newKept = doc.addPane(to: api, tab: PaneTab(agent: "shell"))
        let kept = try #require(newKept)
        let newLeft = doc.addPane(to: api, tab: PaneTab(agent: "shell"))
        let left = try #require(newLeft)
        let newOther = doc.addPane(to: web, tab: PaneTab(agent: "claude"))
        let other = try #require(newOther)
        doc.minimizePane(other)
        let tabs = doc.workspace.tabs.count
        doc.openPanesTogether([other, kept, other])
        let tab = try #require(doc.activeWorkspaceTab)
        #expect(doc.workspace.tabs.count == tabs + 1)
        #expect(tab.pickedPaneIDs == [other, kept] && !tab.isAgents)
        #expect(doc.webPaneIsVisible(kept) && doc.webPaneIsVisible(other) && !doc.webPaneIsVisible(left))
        #expect(doc.pane(other)?.pane.isMinimized == false)
        #expect(doc.workspace.focusedPaneID == other)
    }

    @Test func pickedPaneIDsRoundTripAndStayOptional() throws {
        var tab = WorkspaceTab(kind: .composition, snapshot: WorkspaceSnapshot())
        let plain = String(data: try JSONEncoder().encode(tab), encoding: .utf8) ?? ""
        #expect(!plain.contains("pickedPaneIDs"))
        tab.pickedPaneIDs = [PaneID(rawValue: "one")]
        #expect(try JSONDecoder().decode(WorkspaceTab.self, from: JSONEncoder().encode(tab)) == tab)
    }
}
