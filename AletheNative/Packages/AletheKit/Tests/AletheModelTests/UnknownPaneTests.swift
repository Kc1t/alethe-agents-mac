import AletheFoundation
@testable import AletheModel
import Foundation
import Testing

@Suite struct UnknownPaneTests {
    private let invented = #"{"kind":"chat","chatConversationId":"conv-1","layout":{"split":[0.4,0.6],"pinned":true}}"#

    private func object(_ data: Data) throws -> NSDictionary {
        try #require(try JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }

    @Test func anInventedKindIsKeptAsItCame() throws {
        let content = try JSONDecoder().decode(PaneContent.self, from: Data(invented.utf8))
        guard case .unknown(let kind, let fields) = content else {
            Issue.record("expected an unknown pane, got \(content)")
            return
        }
        #expect(kind == "chat")
        #expect(fields["chatConversationId"] == .string("conv-1"))
        #expect(content.kind == .unknown && content.kindName == "chat" && content.isUnknown)
        #expect(!content.isTerminal && content.filePath == nil)
        #expect(try object(JSONEncoder().encode(content)) == object(Data(invented.utf8)))
    }

    @Test func theWordUnknownIsNotTakenForAKnownKind() throws {
        let content = try JSONDecoder().decode(PaneContent.self, from: Data(#"{"kind":"unknown","x":1}"#.utf8))
        #expect(content == .unknown(kind: "unknown", fields: ["kind": .string("unknown"), "x": .number(1)]))
    }

    @Test func aWorkspaceWithAnInventedPaneOpensSavesAndReopensWithoutLoss() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "alethe-unknown-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "workspace.json")
        let project = ProjectID.make().rawValue, tab = TabID.make().rawValue
        let terminal = PaneID.make().rawValue, chat = PaneID.make().rawValue
        let file = """
        {"schemaVersion":\(WorkspaceDocument.currentVersion),"groups":[],"ungroupedProjectIDs":["\(project)"],
         "projects":[{"id":"\(project)","name":"a","color":"blue","folder":"/a","createdAt":"2026-09-01T12:00:00Z",
           "panes":[
             {"id":"\(terminal)","content":{"kind":"terminal"},"activeTabID":"\(tab)",
              "tabs":[{"id":"\(tab)","agent":"shell","unrestricted":false,"extraArguments":[],
                       "createdAt":"2026-09-01T12:00:00Z"}]},
             {"id":"\(chat)","content":\(invented),"tabs":[]}]}],
         "workspace":{"openProjectIDs":[],"containerWeights":[],"gridWeights":{}}}
        """
        try Data(file.utf8).write(to: url)

        let store = DocumentStore<WorkspaceDocument>(url: url)
        let (document, outcome) = try await store.load()
        #expect(outcome == .loaded)
        let panes = try #require(document.projects.first?.panes)
        #expect(panes.map(\.id.rawValue) == [terminal, chat])
        #expect(panes.last?.content.kindName == "chat")
        try await store.save(document, revision: 1)

        let saved = try object(Data(contentsOf: url))
        let savedPanes = try #require((saved["projects"] as? [NSDictionary])?.first?["panes"] as? [NSDictionary])
        #expect(savedPanes.last?["content"] as? NSDictionary == (try object(Data(invented.utf8))))

        let (reopened, again) = try await DocumentStore<WorkspaceDocument>(url: url).load()
        #expect(again == .loaded)
        #expect(reopened == document)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(leftovers == ["workspace.json"])
    }

    @Test func exportingToTheWindowsFileKeepsTheOriginalKind() throws {
        let content = try JSONDecoder().decode(PaneContent.self, from: Data(invented.utf8))
        let project = Project(name: "a", folder: "/a", panes: [Pane(content: content)])
        let exported = try object(WebProjectFile.data(project))
        let terminals = try #require(exported["terminals"] as? [NSDictionary])
        #expect(terminals.compactMap { $0["kind"] as? String } == ["chat"])
    }
}
