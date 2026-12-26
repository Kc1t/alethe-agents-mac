import AletheFoundation
@testable import AletheModel
import Foundation
import Testing

@Suite struct UnknownPaneTests {
    private let invented = #"{"kind":"whiteboard","boardId":"conv-1","layout":{"split":[0.4,0.6],"pinned":true}}"#

    private func json(_ data: Data) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: data)
    }

    @Test func anInventedKindIsKeptAsItCame() throws {
        let content = try JSONDecoder().decode(PaneContent.self, from: Data(invented.utf8))
        guard case .unknown(let kind, let fields) = content else {
            Issue.record("expected an unknown pane, got \(content)")
            return
        }
        #expect(kind == "whiteboard")
        #expect(fields["boardId"] == .string("conv-1"))
        #expect(content.kind == .unknown && content.kindName == "whiteboard" && content.isUnknown)
        #expect(!content.isTerminal && content.filePath == nil)
        #expect(try json(JSONEncoder().encode(content)) == json(Data(invented.utf8)))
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
        #expect(panes.last?.content.kindName == "whiteboard")
        try await store.save(document, revision: 1)

        let saved = try json(Data(contentsOf: url))
        let savedPanes = saved.objectValue?["projects"]?.arrayValue?.first?.objectValue?["panes"]?.arrayValue
        #expect(savedPanes?.last?.objectValue?["content"] == (try json(Data(invented.utf8))))

        let (reopened, again) = try await DocumentStore<WorkspaceDocument>(url: url).load()
        #expect(again == .loaded)
        #expect(reopened == document)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(leftovers == ["workspace.json"])
    }

    @Test func aContentWithoutItsKindStillSavesTheKind() throws {
        let content = PaneContent.unknown(kind: "whiteboard", fields: ["boardId": .string("conv-1")])
        let decoded = try JSONDecoder().decode(PaneContent.self, from: JSONEncoder().encode(content))
        #expect(decoded.kindName == "whiteboard")
    }

    @Test func exportingToTheWindowsFileKeepsTheKindAndFieldsOnce() throws {
        let content = try JSONDecoder().decode(PaneContent.self, from: Data(invented.utf8))
        let pane = Pane(content: content)
        var project = Project(name: "a", folder: "/a", panes: [pane])
        project.webConfiguration = ["terminals": .array([
            .object(["id": .string(pane.id.rawValue), "kind": .string("whiteboard"), "tabs": .array([])]),
            .object(["id": .string("plugin"), "kind": .string("plugin"), "tabs": .array([])]),
        ])]
        let terminals = try json(WebProjectFile.data(project)).objectValue?["terminals"]?.arrayValue ?? []
        #expect(terminals.compactMap { $0.objectValue?["kind"]?.stringValue } == ["whiteboard", "plugin"])
        let chat = terminals.first?.objectValue
        #expect(chat?["id"] == .string(pane.id.rawValue))
        #expect(chat?["boardId"] == .string("conv-1"))
        #expect(chat?["layout"]?.objectValue?["pinned"] == .bool(true))
    }
}
