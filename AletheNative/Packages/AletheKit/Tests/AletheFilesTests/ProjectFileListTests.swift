@testable import AletheFiles
import Foundation
import Testing

@Suite("Project file list for chat mentions")
struct ProjectFileListTests {
    @Test func aFolderWithoutGitIsWalkedSkippingBuildFolders() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "alethe-list-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        for path in ["src/main.swift", "node_modules/x/index.js", "build/out.o", "README.md"] {
            let file = root.appending(path: path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try Data("x".utf8).write(to: file)
        }
        let files = ProjectFileList.walk(root).sorted()
        #expect(files == ["README.md", "src/main.swift"])
    }
}
