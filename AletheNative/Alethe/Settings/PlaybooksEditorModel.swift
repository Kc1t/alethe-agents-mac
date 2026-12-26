import AletheOrchestrator
import AppKit
import Foundation
import Observation

@Observable
@MainActor
final class PlaybooksEditorModel {
    static let shared = PlaybooksEditorModel()
    private(set) var draft: PlaybooksDraft?
    private(set) var savedDraft: PlaybooksDraft?
    private(set) var custom = false
    private(set) var path = ""
    private(set) var failure: String?
    private(set) var failedText: String?
    private(set) var resetFailure: String?
    private(set) var saveFailure: String?
    private(set) var notice: String?
    private(set) var busy = false
    var confirmingReset = false
    var copied = false
    var book = ""
    @ObservationIgnored private let file = PlaybooksFile.standard()

    var isEdited: Bool { draft != nil && draft != savedDraft }

    private struct Outcome: Sendable {
        var contents: PlaybooksFile.Contents?
        var error: String?
    }

    nonisolated private static func run(
        _ work: @escaping @Sendable () throws(PlaybooksFileError) -> PlaybooksFile.Contents
    ) async -> Outcome {
        await Task.detached(priority: .userInitiated) { () -> Outcome in
            do throws(PlaybooksFileError) {
                return Outcome(contents: try work(), error: nil)
            } catch {
                return Outcome(contents: nil, error: error.message)
            }
        }.value
    }

    func open() async {
        guard !isEdited, !busy else { return }
        let file = self.file
        let outcome = await Self.run { () throws(PlaybooksFileError) in try file.read() }
        guard !isEdited, !busy else { return }
        show(outcome)
    }

    func load() async {
        let file = self.file
        show(await Self.run { () throws(PlaybooksFileError) in try file.read() })
    }

    private func show(_ outcome: Outcome) {
        guard let contents = outcome.contents else {
            failure = outcome.error
            failedText = nil
            draft = nil
            return
        }
        custom = contents.custom
        path = contents.path
        do throws(PlaybooksDraftError) {
            let opened = try PlaybooksDraft(text: contents.text)
            draft = opened
            savedDraft = opened
            saveFailure = nil
            failure = nil
            failedText = nil
            if !opened.books.contains(where: { $0.id == book }) { book = opened.books.first?.id ?? "" }
        } catch {
            failure = error.message
            failedText = contents.text
            draft = nil
        }
    }

    func edit(_ change: (inout PlaybooksDraft) -> Void) {
        guard var draft else { return }
        change(&draft)
        self.draft = draft
        notice = nil
    }

    func discard() {
        draft = savedDraft
        saveFailure = nil
        notice = nil
    }

    func save(_ orchestrator: OrchestratorService) async {
        guard let draft, !busy else { return }
        busy = true
        saveFailure = nil
        let (file, text) = (self.file, draft.yaml)
        let outcome = await Self.run { () throws(PlaybooksFileError) in try file.write(text) }
        busy = false
        guard outcome.error == nil else {
            saveFailure = outcome.error
            notice = nil
            return
        }
        savedDraft = draft
        custom = true
        notice = "settings.playbooks.saved"
        await orchestrator.syncPlaybooks()
    }

    func reset(_ orchestrator: OrchestratorService) async {
        busy = true
        resetFailure = nil
        let file = self.file
        let outcome = await Self.run { () throws(PlaybooksFileError) in try file.reset() }
        busy = false
        confirmingReset = false
        guard outcome.error == nil else {
            resetFailure = outcome.error
            return
        }
        show(outcome)
        await orchestrator.syncPlaybooks()
    }

    func copyFailedText() {
        guard let failedText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(failedText, forType: .string)
        copied = true
    }
}
