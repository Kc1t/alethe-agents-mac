@testable import AletheIntegrations
import AletheModel
import Foundation
import Testing

extension GistSyncServiceTests {
    @Test func pullingNeverBringsTrustedFoldersFromAnotherComputer() async throws {
        func trusted(by local: String?) async throws -> OrderedJSON? {
            var theirs = try JSONConfigEditor(parsing: await Self.preferencesJSON())
            try theirs.set(.array([.string("/theirs")]), at: ["orchestration", "trustedFolders"])
            let workspace = try await Self.workspaceJSON(projects: ["one"]), preferences = theirs.rendered()
            let fixture = try Fixture(["GET /gists/native": { _ in
                Self.gist("native", files: ["workspace.json": ["content": workspace, "truncated": false],
                                            "preferences.json": ["content": preferences]])
            }], state: GistSyncState(login: "octo", gistID: "native"))
            defer { fixture.cleanUp() }
            if let local { try fixture.write("preferences.json", local) }
            guard case .replacesProfile(let staged) = try await fixture.service().pull() else { return .null }
            let pulled = try Data(contentsOf: staged.profileFolder.appending(path: "preferences.json"))
            return try JSONConfigEditor(parsing: pulled).value(at: ["orchestration", "trustedFolders"])
        }
        #expect(try await trusted(by: nil) == nil)
        let mine = #"{"schemaVersion":2,"orchestration":{"trustedFolders":["/mine"]}}"#
        #expect(try await trusted(by: mine) == .array([.string("/mine")]))
    }
}
