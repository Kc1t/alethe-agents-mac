@testable import AletheModel
import Foundation
import Testing

@Suite struct AgentsTabTests {
    private struct Sample {
        var doc = WorkspaceDocument()
        var shop: ProjectID
        var site: ProjectID
        var planner: PaneID
        var agent: PaneID
        var other: PaneID
    }

    private func sample() throws -> Sample {
        var doc = WorkspaceDocument()
        let shop = doc.addProject(name: "Shop", folder: "/shop")
        let site = doc.addProject(name: "Site", folder: "/site")
        let planner = doc.addBackgroundPane(to: shop, tab: PaneTab(agent: "claude"))
        let agent = doc.addBackgroundPane(to: site, tab: PaneTab(agent: "codex"))
        let other = doc.addBackgroundPane(to: site, tab: PaneTab(agent: "claude"))
        doc.openWebProject(shop)
        return Sample(doc: doc, shop: shop, site: site, planner: try #require(planner), agent: try #require(agent),
                      other: try #require(other))
    }

    @Test func theTabAppearsWithoutTakingTheScreen() throws {
        var sample = try sample()
        let active = sample.doc.workspace.activeTabID
        sample.doc.setAgentPanes([sample.planner, sample.agent], opening: true)
        #expect(sample.doc.agentsTab?.paneIDs == [sample.planner, sample.agent])
        #expect(sample.doc.workspace.activeTabID == active)
        #expect(sample.doc.workspace.openProjectIDs == [sample.shop])
        #expect(!sample.doc.isShowingAgents)
    }

    @Test func itShowsOnlyTheAgentsInAConversation() throws {
        var sample = try sample()
        sample.doc.showAgents([sample.planner, sample.agent], focusing: sample.agent)
        #expect(sample.doc.isShowingAgents)
        #expect(sample.doc.workspace.flat)
        #expect(sample.doc.workspace.openProjectIDs == [sample.shop, sample.site])
        #expect(sample.doc.workspace.focusedPaneID == sample.agent)
        #expect(sample.doc.webPaneIsVisible(sample.agent))
        #expect(!sample.doc.webPaneIsVisible(sample.other))
        #expect(sample.doc.onScreenPaneCount(web: true) == 2)
        let hidden = try #require(sample.doc.pane(sample.other)?.pane.activeTab?.id)
        #expect(sample.doc.mountedTabIDs.count == 2)
        #expect(!sample.doc.mountedTabIDs.contains(hidden))
    }

    @Test func anAgentThatJoinsShowsUpAndTheFocusStays() throws {
        var sample = try sample()
        sample.doc.showAgents([sample.planner, sample.agent], focusing: sample.agent)
        sample.doc.setAgentPanes([sample.planner, sample.agent, sample.other], opening: true)
        #expect(sample.doc.webPaneIsVisible(sample.other))
        #expect(sample.doc.workspace.focusedPaneID == sample.agent)
        sample.doc.setAgentPanes([sample.planner, sample.other], opening: false)
        #expect(!sample.doc.webPaneIsVisible(sample.agent))
        #expect(sample.doc.workspace.focusedPaneID == sample.planner)
        #expect(sample.doc.workspace.tabs.count { $0.isAgents } == 1)
    }

    @Test func aTabThePersonClosedStaysClosedUntilAnotherAgentStarts() throws {
        var sample = try sample()
        sample.doc.showAgents([sample.planner, sample.agent])
        let tab = try #require(sample.doc.agentsTab?.id)
        sample.doc.closeWorkspaceTab(tab)
        #expect(sample.doc.workspace.closedTabs.isEmpty)
        sample.doc.setAgentPanes([sample.planner], opening: false)
        #expect(sample.doc.agentsTab == nil)
        sample.doc.setAgentPanes([sample.planner, sample.other], opening: true)
        #expect(sample.doc.agentsTab?.paneIDs == [sample.planner, sample.other])
    }

    @Test func itLeavesWithTheLastConversation() throws {
        var sample = try sample()
        sample.doc.showAgents([sample.planner, sample.agent])
        sample.doc.setAgentPanes([], opening: false)
        #expect(sample.doc.agentsTab == nil)
        #expect(sample.doc.workspace.openProjectIDs == [sample.shop])
        #expect(!sample.doc.workspace.flat)
    }

    @Test func whatIsOpenedFromItGoesToItsOwnProject() throws {
        var sample = try sample()
        sample.doc.showAgents([sample.planner, sample.agent])
        let opened = sample.doc.addPane(to: sample.site, tab: PaneTab(agent: "shell"))
        let added = try #require(opened)
        #expect(!sample.doc.isShowingAgents)
        #expect(sample.doc.webPaneIsVisible(added))
        #expect(sample.doc.agentsTab?.paneIDs == [sample.planner, sample.agent])

        sample.doc.showAgents([sample.planner, sample.agent])
        sample.doc.openInTab(sample.site)
        #expect(sample.doc.workspace.openProjectIDs == [sample.site])
        #expect(!sample.doc.workspace.flat)
    }

    @Test func oneOfThemCanBeShownAloneAndBack() throws {
        var sample = try sample()
        sample.doc.showAgents([sample.planner, sample.agent])
        sample.doc.isolate(sample.agent)
        #expect(sample.doc.isShowingAgents)
        #expect(sample.doc.workspace.isolatedPaneID == sample.agent)
        sample.doc.isolate(nil)
        #expect(sample.doc.workspace.flat)
        #expect(sample.doc.onScreenPaneCount(web: true) == 2)
    }

    @Test func itIsNotThereWhenAletheOpensAgain() throws {
        var sample = try sample()
        sample.doc.showAgents([sample.planner, sample.agent])
        var reopened = try JSONDecoder().decode(WorkspaceDocument.self, from: JSONEncoder().encode(sample.doc))
        #expect(reopened.agentsTab?.paneIDs == [sample.planner, sample.agent])
        reopened.repair()
        #expect(reopened.agentsTab == nil)
        #expect(reopened.workspace.openProjectIDs == [sample.shop])
        #expect(!reopened.workspace.flat)
        #expect(reopened.workspace.history.allSatisfy { entry in
            reopened.workspace.tabs.contains { $0.id == entry.tabID }
        })
    }
}
