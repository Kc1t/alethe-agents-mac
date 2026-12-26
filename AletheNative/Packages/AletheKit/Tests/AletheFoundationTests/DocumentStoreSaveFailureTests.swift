@testable import AletheFoundation
import Foundation
import Synchronization
import Testing

private struct Note: VersionedDocument, Equatable {
    static let currentVersion = 1
    static let migrations: [Int: @Sendable (inout JSONObject) throws -> Void] = [:]
    static let initial = Note(schemaVersion: 1, text: "")
    var schemaVersion: Int
    var text: String
}

@Suite struct DocumentStoreSaveFailureTests {
    private func lockedFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "alethe-save-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        return folder
    }

    private func unlock(_ folder: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
    }

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<200 where !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    @Test func aFailedSaveIsReportedAndRetriedUntilItWorks() async throws {
        let folder = try lockedFolder()
        defer {
            try? unlock(folder)
            try? FileManager.default.removeItem(at: folder)
        }
        let url = folder.appending(path: "doc.json")
        let outcomes = Mutex<[DocumentSaveOutcome]>([])
        let store = DocumentStore<Note>(url: url, debounce: .milliseconds(10), retryDelay: .milliseconds(100))
        await store.observeSaves { outcome in outcomes.withLock { $0.append(outcome) } }
        await store.scheduleSave(Note(schemaVersion: 1, text: "kept"), revision: 1)
        await waitUntil { outcomes.withLock { $0.count } >= 2 }
        let failures = outcomes.withLock { $0 }
        #expect(failures.count >= 2)
        #expect(failures.allSatisfy { $0 != .saved })
        try unlock(folder)
        await waitUntil { outcomes.withLock { $0.last } == .saved }
        #expect(outcomes.withLock { $0.last } == .saved)
        let (document, _) = try await DocumentStore<Note>(url: url).load()
        #expect(document.text == "kept")
    }

    @Test func aFailedFlushThrowsReportsAndKeepsTheDocumentForTheRetry() async throws {
        let folder = try lockedFolder()
        defer {
            try? unlock(folder)
            try? FileManager.default.removeItem(at: folder)
        }
        let url = folder.appending(path: "doc.json")
        let outcomes = Mutex<[DocumentSaveOutcome]>([])
        let store = DocumentStore<Note>(url: url, retryDelay: .milliseconds(100))
        await store.observeSaves { outcome in outcomes.withLock { $0.append(outcome) } }
        await #expect(throws: (any Error).self) {
            try await store.save(Note(schemaVersion: 1, text: "flushed"), revision: 1)
        }
        #expect(outcomes.withLock { $0.first } != nil)
        #expect(outcomes.withLock { $0.first } != .saved)
        try unlock(folder)
        await waitUntil { outcomes.withLock { $0.last } == .saved }
        let (document, _) = try await DocumentStore<Note>(url: url).load()
        #expect(document.text == "flushed")
    }
}
