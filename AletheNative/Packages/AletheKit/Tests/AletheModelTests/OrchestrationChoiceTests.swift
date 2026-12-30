@testable import AletheModel
import Foundation
import Testing

private struct Opened {
    var document: WorkspaceDocument
    let project: ProjectID
    let pane: PaneID
    let tab: TabID
}

private func opened(_ choice: Bool?) throws -> Opened {
    var document = WorkspaceDocument()
    let project = Project(name: "Demo", folder: "/tmp/demo")
    document.projects = [project]
    let tab = PaneTab(agent: "claude")
    let added = document.addPane(to: project.id, tab: tab)
    let pane = try #require(added)
    document.updatePane(pane) { $0.orchestrate = choice }
    return Opened(document: document, project: project.id, pane: pane, tab: tab.id)
}

@Suite struct OrchestrationChoiceTests {
    @Test func aTerminalKeepsWhatWasPickedWhenItWasOpened() throws {
        for (picked, expected) in [(true, OrchestrationChoice.chosen), (false, .declined), (nil, .undecided)] {
            let made = try opened(picked)
            let saved = try JSONDecoder().decode(WorkspaceDocument.self, from: JSONEncoder().encode(made.document))
            #expect(saved.project(made.project)?.orchestrationChoice(tab: made.tab) == expected)
        }
    }

    @Test func aChatIsFoundByItsConversation() throws {
        var made = try opened(nil)
        let added = made.document.addPane(to: made.project, content: .chat(conversationId: "c1"))
        let chat = try #require(added)
        made.document.updatePane(chat) { $0.orchestrate = false }
        #expect(made.document.project(made.project)?.orchestrationChoice(conversation: "c1") == .declined)
        #expect(made.document.project(made.project)?.orchestrationChoice(conversation: "gone") == .undecided)
    }

    @Test func aBoardOpenedForTheTerminalCountsAsChosen() throws {
        var made = try opened(false)
        let added = made.document.addPane(to: made.project, content: .orchestrator)
        let board = try #require(added)
        let pane = made.pane
        made.document.updateProject(made.project) {
            $0.groupPanes([pane, board], kind: "orchestration", plannerId: pane)
        }
        #expect(made.document.project(made.project)?.orchestrationChoice(tab: made.tab) == .chosen)
    }

    @Test func aCopyKeepsTheChoice() throws {
        var made = try opened(false)
        let added = made.document.duplicatePane(made.pane)
        let copy = try #require(added)
        #expect(made.document.pane(copy)?.pane.orchestrate == false)
    }

    @Test func theLastTerminalRemembersTheChoice() throws {
        let last = TerminalCreation(agent: "claude", orchestrate: false)
        let saved = try JSONDecoder().decode(TerminalCreation.self, from: JSONEncoder().encode(last))
        #expect(saved.orchestrate == false)
    }
}
