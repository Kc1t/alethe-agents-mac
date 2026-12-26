@testable import AletheModel
import Foundation
import Testing

struct CrashResumeTests {
    private struct Sample {
        var document = WorkspaceDocument()
        var project: ProjectID
        var claude = PaneTab(agent: "claude", sessionID: "s1")
        var unsaved = PaneTab(agent: "codex")
        var shell = PaneTab(agent: "shell", sessionID: "s2")

        init() {
            project = document.addProject(name: "site", folder: "/site")
            for tab in [claude, unsaved, shell] { _ = document.addPane(to: project, tab: tab) }
        }

        func ref(_ tab: PaneTab) -> WorkingAgentRef {
            let pane = document.paneHolding(tab.id)?.pane.id.rawValue ?? ""
            return WorkingAgentRef(projectId: project.rawValue, terminalId: pane, tabId: tab.id.rawValue)
        }
    }

    @Test func onlyWorkingAgentsWithASavedConversationAreRecorded() {
        let sample = Sample()
        let working: Set<TabID> = [sample.claude.id, sample.unsaved.id, sample.shell.id]
        #expect(CrashResume.workingAgents(in: sample.document, working: working) == [sample.ref(sample.claude)])
        #expect(CrashResume.workingAgents(in: sample.document, working: []).isEmpty)
    }

    @Test func theOfferSkipsClosedShellAndUnsavedAgents() {
        let sample = Sample()
        let gone = WorkingAgentRef(projectId: sample.project.rawValue, terminalId: "x", tabId: "gone")
        var moved = sample.ref(sample.claude)
        moved.projectId = "other"
        let refs = [moved, sample.ref(sample.claude), sample.ref(sample.claude), sample.ref(sample.unsaved),
                    sample.ref(sample.shell), gone]
        #expect(CrashResume.offerable(refs, in: sample.document) == [sample.ref(sample.claude)])
    }

    @Test func theRecordIsReadOnlyOnce() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "resume-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let ref = WorkingAgentRef(projectId: "p", terminalId: "t", tabId: "a")
        var writer = WorkingAgentsFile(folder: folder)
        writer.record([ref])
        var next = WorkingAgentsFile(folder: folder)
        #expect(next.take() == [ref])
        #expect(next.take().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: next.url.path))
    }

    @Test func anEmptyListRemovesTheRecord() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "resume-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        var file = WorkingAgentsFile(folder: folder)
        file.record([WorkingAgentRef(projectId: "p", terminalId: "t", tabId: "a")])
        #expect(FileManager.default.fileExists(atPath: file.url.path))
        file.record([])
        #expect(!FileManager.default.fileExists(atPath: file.url.path))
    }
}

@MainActor
struct ResumeRunTests {
    private final class Fake {
        var now: Duration = .zero
        var quietSince: [String: Duration] = [:]
        var readyAt: [String: Duration] = [:]
        var missing: Set<String> = []
        var broken: Set<String> = []
        var log: [String] = []
    }

    private func io(_ fake: Fake) -> ResumeIO {
        ResumeIO(
            exists: { !fake.missing.contains($0.tabId) },
            focus: { fake.log.append("focus \($0.tabId)") },
            isReady: { ref in
                guard !fake.broken.contains(ref.tabId) else { return .failed }
                return fake.readyAt[ref.tabId].map { fake.now >= $0 ? .ready : .waiting } ?? .waiting
            },
            quietFor: { fake.now - (fake.quietSince[$0.tabId] ?? .zero) },
            submit: { ref, message in
                fake.log.append("send \(ref.tabId) at \(fake.now.components.seconds): \(message)")
                return true
            },
            elapsed: { fake.now },
            sleep: { fake.now += $0 })
    }

    private func ref(_ id: String) -> WorkingAgentRef {
        WorkingAgentRef(projectId: "p", terminalId: "t", tabId: id)
    }

    @Test func eachAgentIsSentTheMessageInTurnOnceItIsQuiet() async {
        let fake = Fake()
        fake.readyAt = ["a": .seconds(1), "b": .zero]
        fake.quietSince = ["a": .seconds(3), "b": .zero]
        var statuses: [String] = []
        let sent = await ResumeRun.run([ref("a"), ref("b")], message: "go", io: io(fake)) { ref, status in
            statuses.append("\(ref.tabId) \(status.rawValue)")
        }
        #expect(sent == 2)
        #expect(fake.log == ["focus a", "send a at 5: go", "focus b", "send b at 5: go"])
        #expect(statuses == ["a sending", "a sent", "b sending", "b sent"])
    }

    @Test func oneThatFailsDoesNotStopTheOthers() async {
        let fake = Fake()
        fake.missing = ["gone"]
        fake.readyAt = ["late": .seconds(60), "ok": .zero]
        var statuses: [String] = []
        let targets = [ref("gone"), ref("late"), ref("ok")]
        let sent = await ResumeRun.run(targets, message: "go", io: io(fake)) { ref, status in
            statuses.append("\(ref.tabId) \(status.rawValue)")
        }
        #expect(sent == 1)
        #expect(statuses == ["gone failed", "late sending", "late failed", "ok sending", "ok sent"])
    }

    @Test func anAgentThatStartedWithoutItsConversationFailsAtOnce() async {
        let fake = Fake()
        fake.broken = ["fresh"]
        let sent = await ResumeRun.run([ref("fresh")], message: "go", io: io(fake))
        #expect(sent == 0)
        #expect(fake.now == .zero)
        #expect(!fake.log.contains { $0.hasPrefix("send") })
    }
}
