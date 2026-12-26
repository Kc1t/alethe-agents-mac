@testable import AletheModel
import Foundation
import Testing

@Suite struct WorkspaceTabOrderTests {
    private func tabs(_ pinned: [Bool]) -> [WorkspaceTab] {
        pinned.map { WorkspaceTab(kind: .project, pinned: $0, snapshot: WorkspaceSnapshot()) }
    }

    @Test func movesATabAndKeepsPinnedTabsFirst() {
        let strip = tabs([true, false, false, false])
        let ids = strip.map(\.id)
        #expect(WorkspaceTabOrder.move(strip, id: ids[3], to: 1).map(\.id) == [ids[0], ids[3], ids[1], ids[2]])
        #expect(WorkspaceTabOrder.move(strip, id: ids[2], to: 0).map(\.id) == [ids[0], ids[2], ids[1], ids[3]])
        #expect(WorkspaceTabOrder.move(strip, id: ids[0], to: 3).map(\.id) == ids)
    }

    @Test func anOpenTabKeepsItsPlaceAndANewOneGoesLast() {
        let strip = tabs([false, false, false])
        var reopened = strip[0]
        reopened.updatedAt = Date(timeIntervalSince1970: 1)
        #expect(WorkspaceTabOrder.placeOpened(strip, reopened).map(\.id) == strip.map(\.id))
        let added = tabs([false])[0]
        #expect(WorkspaceTabOrder.placeOpened(strip, added).last?.id == added.id)
    }

    @Test func dropsTheUnpinnedTabUsedLeastRecently() {
        let strip = tabs([false, false, true])
        let history = [strip[1], strip[0], strip[2]].map {
            WorkspaceHistoryEntry(tabID: $0.id, snapshot: WorkspaceSnapshot())
        }
        #expect(WorkspaceTabOrder.tabToDrop(strip, history: history, keeping: strip[0].id)?.id == strip[1].id)
        #expect(WorkspaceTabOrder.tabToDrop([strip[2], strip[0]], history: [], keeping: strip[0].id)?.id == strip[2].id)
    }

    @Test func renamingTrimsAndAnEmptyNameGoesBackToTheContents() throws {
        var doc = WorkspaceDocument()
        let project = doc.addProject(name: "api", folder: "/api")
        doc.openInTab(project)
        let tab = try #require(doc.workspace.tabs.first)
        doc.renameWorkspaceTab(tab.id, to: "  Backend  ")
        #expect(doc.workspace.tabs.first?.customLabel == "Backend")
        doc.renameWorkspaceTab(tab.id, to: "   ")
        #expect(doc.workspace.tabs.first?.customLabel == nil)
    }

    @Test func customLabelRoundTripsAndStaysOptional() throws {
        var tab = tabs([false])[0]
        let plain = String(data: try JSONEncoder().encode(tab), encoding: .utf8) ?? ""
        #expect(!plain.contains("customLabel"))
        tab.customLabel = "Backend"
        #expect(try JSONDecoder().decode(WorkspaceTab.self, from: JSONEncoder().encode(tab)) == tab)
    }

    @Test func reopeningAProjectTabKeepsItsPlaceInTheStrip() {
        var doc = WorkspaceDocument()
        let ids = ["a", "b", "c"].map { doc.addProject(name: $0, folder: "/" + $0) }
        for id in ids { doc.openWebProject(id) }
        let order = doc.workspace.tabs.map(\.id)
        doc.openWebProject(ids[0])
        #expect(doc.workspace.tabs.map(\.id) == order)
        #expect(doc.workspace.activeTabID == order.first)
    }
}
