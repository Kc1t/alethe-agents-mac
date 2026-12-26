@testable import AletheModel
import Foundation
import Testing

@MainActor
@Suite struct DocumentModelSaveFailureTests {
    @Test func warnsOnceWhileSavesFailAndConfirmsWhenTheyWorkAgain() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "alethe-model-save-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let model = await WorkspaceModel.load(from: folder.appending(path: "workspace.json"),
                                              retryDelay: .milliseconds(100))
        var warnings: [String] = []
        var recoveries = 0
        model.onSaveFailed = { warnings.append($0) }
        model.onSaveRecovered = { recoveries += 1 }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
            try? FileManager.default.removeItem(at: folder)
        }

        model.update { $0.addProject(name: "Kept", folder: "/kept") }
        for _ in 0..<150 where model.saveFailure == nil { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(350))
        #expect(model.saveFailure != nil)
        #expect(warnings.count == 1)
        #expect(recoveries == 0)

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        for _ in 0..<150 where model.saveFailure != nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(model.saveFailure == nil)
        #expect(recoveries == 1)
        #expect(warnings.count == 1)
    }
}
