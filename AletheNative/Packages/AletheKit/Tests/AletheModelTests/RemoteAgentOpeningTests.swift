@testable import AletheModel
import Foundation
import Testing

@Suite struct RemoteAgentOpeningTests {
    @Test func aRemoteAgentOpensSharedInItsProjectFolder() throws {
        var doc = WorkspaceDocument()
        let site = doc.addProject(name: "site", folder: "/p/site")
        _ = doc.addProject(name: "other", folder: "/p/other")

        let newOpened = doc.openRemoteAgent("codex", in: site)
        let opened = try #require(newOpened)

        let shared = doc.remoteSharedTerminals
        #expect(shared.map(\.tab.id) == [opened])
        #expect(shared.first?.tab.agent == "codex")
        #expect(shared.first?.tab.unrestricted == false)
        #expect(shared.first?.projectID == site)
        #expect(shared.first?.cwd == "/p/site")
        #expect(doc.workspace.selectedProjectID == site)
        #expect(doc.workspace.focusedPaneID == shared.first?.paneID)
    }

    @Test func anUnknownProjectOpensNothing() {
        var doc = WorkspaceDocument()
        _ = doc.addProject(name: "site", folder: "/p/site")
        let before = doc

        #expect(doc.openRemoteAgent("claude", in: ProjectID(rawValue: "gone")) == nil)
        #expect(doc == before)
    }

    @Test func sharedFoldersComeFromProjectsWithASharedTerminal() throws {
        var doc = WorkspaceDocument()
        let shop = doc.addProject(name: "shop", folder: "/p/shop")
        let secret = doc.addProject(name: "secret", folder: "/p/secret")
        let newPane = doc.addPane(to: shop, tab: PaneTab(agent: "claude", workingDirectory: "/p/libs/ui"))
        let pane = try #require(newPane)
        _ = doc.addPane(to: secret, tab: PaneTab(agent: "codex"))
        #expect(doc.remoteSharedProjectFolders.isEmpty)

        doc.setRemoteShared(pane, true)

        #expect(doc.remoteSharedProjectFolders == ["/p/shop", "/p/libs/ui"])
    }
}
