import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private func refusal(_ text: String) -> String {
    do throws(PlaybooksDraftError) {
        _ = try PlaybooksDraft(text: text)
        return ""
    } catch {
        return error.message
    }
}

@Suite struct PlaybooksDraftTests {
    @Test func theBundledPlaybooksOpenWithTheirProfilesLimitsAndSteps() throws {
        let draft = try PlaybooksDraft(text: PlaybooksFile.bundled)
        #expect(draft.profiles.map(\.id) == ["base", "savings", "aggressive"])
        #expect(draft.profiles[1].name == "Savings")
        #expect(draft.activeProfile == "base")
        #expect(draft.limits == .init(criticalThreshold: 80, stopAt: 95, onBothCritical: "ask", budgetWarnAt: 80))
        let scout = try #require(draft.books.first { $0.id == "scout-then-build" })
        #expect(scout.steps.first?.isLead == true)
        #expect(scout.steps.contains { !$0.isLead && $0.readOnly })
    }

    @Test func aProfileBringsItsOwnLimitsAndKeepsItsEditsToItself() throws {
        var draft = try PlaybooksDraft(text: PlaybooksFile.bundled)
        draft.selectProfile("savings")
        #expect(draft.activeProfile == "savings")
        #expect(draft.limits.criticalThreshold == 70)
        #expect(draft.limits.stopAt == 90)
        draft.setLimit("criticalThreshold", 65)
        #expect(draft.limits.criticalThreshold == 65)
        draft.selectProfile("base")
        #expect(draft.limits.criticalThreshold == 80)
        draft.setLimit("stopAt", 140)
        #expect(draft.limits.stopAt == 100)
        draft.selectProfile("nowhere")
        #expect(draft.activeProfile == "base")
    }

    @Test func stepsChangeTierAndReadOnlyAndTheFileReadsTheSameBack() throws {
        var draft = try PlaybooksDraft(text: PlaybooksFile.bundled)
        let scout = try #require(draft.books.first { $0.id == "scout-then-build" })
        let worker = try #require(scout.steps.first { !$0.isLead })
        draft.setTier("strong", book: scout.id, step: worker.id)
        draft.setReadOnly(!worker.readOnly, book: scout.id, step: worker.id)
        draft.setTier("legendary", book: scout.id, step: worker.id)
        draft.setOnBothCritical("block")
        draft.setBudgetWarnAt(70)

        let reopened = try PlaybooksDraft(text: draft.yaml)
        #expect(reopened == draft)
        let step = reopened.books.first { $0.id == scout.id }?.steps[worker.id]
        #expect(step?.tier == "strong")
        #expect(step?.readOnly == !worker.readOnly)
        #expect(reopened.limits.onBothCritical == "block")
        #expect(reopened.limits.budgetWarnAt == 70)
        let catalog = try PlaybooksLoaded(document: .object(reopened.root), nowMs: 1).usable()
        #expect(catalog.playbooks.count == draft.books.count)
    }

    @Test func anUnchangedDraftWritesTheSameDocument() throws {
        let draft = try PlaybooksDraft(text: PlaybooksFile.bundled)
        #expect(try PlaybooksYAML.parse(draft.yaml) == PlaybooksYAML.parse(PlaybooksFile.bundled))
        #expect(try PlaybooksDraft(text: "\n" + PlaybooksFile.bundled) == draft)
    }

    @Test func aFileTheEditorCannotOpenSaysWhy() {
        #expect(refusal("version: 1\n") == "the file has no playbooks mapping")
        #expect(refusal("playbooks:\n  a: { phases: [x] }\n")
            == "playbook a needs a phases list with an id on every phase")
        #expect(refusal("playbooks: [unclosed\n") == "line 1: expected ',' or ']'")
    }
}
