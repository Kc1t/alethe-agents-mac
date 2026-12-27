@testable import AletheModel
import Foundation
import Testing

@Suite struct QuickSessionsTests {
    @Test func duplicatingKeepsTheAgentFolderAndArgumentsButNotTheSession() throws {
        var doc = WorkspaceDocument()
        let project = doc.addProject(name: "api", folder: "/api")
        var tab = PaneTab(agent: "claude", title: "Reviewer", workingDirectory: "/api/web", sessionID: "abc",
                          unrestricted: true, extraArguments: ["--model", "opus"])
        tab.useRouter9 = true
        let added = doc.addPane(to: project, tab: tab)
        let source = try #require(added)
        let duplicated = doc.duplicatePane(source)
        let copy = try #require(duplicated)
        let made = try #require(doc.pane(copy)?.pane.activeTab)
        #expect(made.agent == "claude" && made.workingDirectory == "/api/web" && made.title == "Reviewer")
        #expect(made.unrestricted && made.extraArguments == ["--model", "opus"] && made.useRouter9 == true)
        #expect(made.sessionID == nil && made.id != tab.id)
        #expect(doc.workspace.focusedPaneID == copy)
    }

    @Test func aQuickShellOpensInTheActiveProjectsFolder() throws {
        var doc = WorkspaceDocument()
        let first = doc.addProject(name: "api", folder: "/api")
        let second = doc.addProject(name: "web", folder: "/web")
        doc.workspace.selectedProjectID = second
        #expect(doc.quickShellProject == second)
        let opened = doc.openQuickShell(in: second)
        let shell = try #require(opened)
        let located = try #require(doc.pane(shell))
        #expect(located.project.id == second && located.pane.activeTab?.agent == "shell")
        #expect(located.pane.activeTab?.workingDirectory == nil)
        #expect(doc.workspace.focusedPaneID == shell)
        #expect(doc.project(first)?.panes.isEmpty == true)
    }

    @Test func noProjectMeansNoQuickShell() {
        #expect(WorkspaceDocument().quickShellProject == nil)
    }
}
