@testable import AletheModel
import Foundation
import Testing

@Suite struct WorkspaceBackgroundPaneTests {
    @Test func aBackgroundPaneLeavesThePersonWhereTheyAre() {
        var document = WorkspaceDocument()
        let shown = document.addProject(name: "Shown", folder: "/shown")
        let other = document.addProject(name: "Other", folder: "/other")
        document.openInTab(shown)
        document.addPane(to: shown, tab: PaneTab(agent: "claude"))
        let before = document.workspace
        let tab = PaneTab(agent: "codex", initialPrompt: "go")

        #expect(document.addBackgroundPane(to: other, tab: tab) != nil)
        #expect(document.workspace == before)
        #expect(document.paneHolding(tab.id)?.project.id == other)
        #expect(!document.mountedTabIDs.contains(tab.id))
        #expect(document.addBackgroundPane(to: ProjectID(rawValue: "none"), tab: tab) == nil)
    }

    @Test func aBackgroundGridTakesTerminalsWithoutChangingTheScreen() throws {
        var document = WorkspaceDocument()
        let shown = document.addProject(name: "Shown", folder: "/shown")
        document.openInTab(shown)
        let before = document.workspace
        let made = document.addBackgroundGrid(named: " Checkout ", in: shown)
        let grid = try #require(made)
        let tab = PaneTab(agent: "claude")

        #expect(document.addBackgroundPane(to: shown, tab: tab, grid: grid) != nil)
        #expect(document.workspace == before)
        #expect(document.project(shown)?.activeGridID == nil)
        #expect(document.project(shown)?.gridName(grid) == "Checkout")
        #expect(document.paneHolding(tab.id)?.pane.gridID == grid)
        #expect(document.addBackgroundGrid(named: "checkout", in: shown) == nil)
    }

    @Test func descriptionsAreTrimmedDatedAndSaved() throws {
        var document = WorkspaceDocument()
        let project = document.addProject(name: "Shop", folder: "/shop")
        let made = document.addBackgroundGrid(named: "Checkout", in: project)
        let grid = try #require(made)
        let date = Date(timeIntervalSince1970: 1_000)
        document.describe(project, as: "  Store \n", at: date)
        document.describe(project, grid: grid, as: String(repeating: "a", count: 3_000), at: date)

        let saved = try JSONDecoder().decode(WorkspaceDocument.self, from: JSONEncoder().encode(document))
        #expect(saved.project(project)?.description == "Store")
        #expect(saved.project(project)?.describedAt == date)
        #expect(saved.project(project)?.grids?.first?.description?.count == WorkspaceDocument.descriptionLimit)
        document.describe(project, as: " ")
        #expect(document.project(project)?.description == nil)
        #expect(document.project(project)?.describedAt == nil)
    }

    @Test func theControlSettingIsOptionalAndRoundTrips() throws {
        let untouched = try JSONEncoder().encode(OrchestrationPreferences())
        #expect(String(bytes: untouched, encoding: .utf8)?.contains("workspaceControl") == false)
        #expect(try JSONDecoder().decode(OrchestrationPreferences.self, from: untouched).workspaceControl == nil)

        var settings = OrchestrationPreferences()
        settings.workspaceControl = true
        let decoded = try JSONDecoder().decode(OrchestrationPreferences.self, from: JSONEncoder().encode(settings))
        #expect(decoded == settings)
        #expect(decoded.normalized.workspaceControl == true)
    }

    @Test func trustedFoldersStartEmptyAndKeepOnlyAbsolutePathsOnce() throws {
        let untouched = try JSONEncoder().encode(OrchestrationPreferences())
        #expect(String(bytes: untouched, encoding: .utf8)?.contains("trustedFolders") == false)

        var settings = OrchestrationPreferences()
        settings.trustedFolders = ["/work", "relative", "/work", "/other"]
        let decoded = try JSONDecoder().decode(OrchestrationPreferences.self, from: JSONEncoder().encode(settings))
        #expect(decoded.trustedFolders == ["/work", "/other"])
        settings.trustedFolders = []
        #expect(settings.normalized.trustedFolders == nil)
    }
}
