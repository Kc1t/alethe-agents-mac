import AletheFoundation
@testable import AletheModel
import Foundation
import Testing

@Suite struct DiffPaneRepositoryTests {
    private func object(_ content: PaneContent) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(content)) as? [String: Any] ?? [:]
    }

    private func project(diffCwd: String) -> Data {
        Data(#"""
        {"id":"p","name":"Shop","color":"#ef4444","defaultCwd":"/work/shop","createdAt":10,
         "terminals":[{"id":"diff-1","kind":"diff","name":"Diff: a.ts","cwd":"\#(diffCwd)","filePath":"src/a.ts",
                       "staged":true,"tabs":[],"activeTabId":"","disabled":false,"laneVisible":null}]}
        """#.utf8)
    }

    @Test func aDiffPaneKeepsItsRepositoryRootAcrossSaves() throws {
        let content = PaneContent.diff(path: "src/a.ts", staged: true, repoRoot: "/work/shop/api")
        #expect(try JSONDecoder().decode(PaneContent.self, from: JSONEncoder().encode(content)) == content)
        #expect(try object(content)["repoRoot"] as? String == "/work/shop/api")
        #expect(content.diffRepoRoot == "/work/shop/api")
    }

    @Test func olderDiffPanesStillOpenInTheProjectFolder() throws {
        let saved = Data(#"{"kind":"diff","path":"src/a.ts","staged":true}"#.utf8)
        let decoded = try JSONDecoder().decode(PaneContent.self, from: saved)
        #expect(decoded == .diff(path: "src/a.ts", staged: true))
        #expect(decoded.diffRepoRoot == nil)
        #expect(try object(.diff(path: "src/a.ts", staged: false))["repoRoot"] == nil)
    }

    @Test func theWebProjectFileCarriesTheRepositoryRootInTheDiffPaneCwd() throws {
        let nested = try WebProjectFile.decode(project(diffCwd: "/work/shop/api"))
        #expect(nested.panes.first?.content == .diff(path: "src/a.ts", staged: true, repoRoot: "/work/shop/api"))
        let raw = try JSONDecoder().decode(JSONObject.self, from: WebProjectFile.data(nested))
        let pane = try #require(raw["terminals"]?.arrayValue?.first?.objectValue)
        #expect(pane["cwd"] == .string("/work/shop/api"))
        #expect(pane["filePath"] == .string("src/a.ts"))
        let plain = try WebProjectFile.decode(project(diffCwd: "/work/shop"))
        #expect(plain.panes.first?.content == .diff(path: "src/a.ts", staged: true))
    }
}
