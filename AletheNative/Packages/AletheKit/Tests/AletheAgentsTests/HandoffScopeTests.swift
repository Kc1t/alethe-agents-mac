@testable import AletheAgents
import Foundation
import Testing

@Suite struct HandoffScopeTests {
    private let header = Handoff.CapsuleHeader(source: .claude, target: .codex, sessionID: "session-1",
                                               cwd: "/nonexistent-alethe-handoff-folder")
    private let events = [
        Handoff.Event(.user, "Build the feature"), Handoff.Event(.assistant, "Edited Sources/Secret.swift"),
        Handoff.Event(.tool, "cat Sources/Secret.swift"), Handoff.Event(.toolResult, "let key = 1"),
        Handoff.Event(.user, "Keep the old terminal open"),
    ]

    @Test func onlyTheExactFullNameWidensTheTransfer() {
        #expect(Handoff.Scope(preference: nil) == .full)
        #expect(Handoff.Scope(preference: "full") == .full)
        #expect(Handoff.Scope(preference: "user-only") == .userOnly)
        #expect(Handoff.Scope(preference: "Full") == .userOnly)
        #expect(Handoff.Scope(preference: "anything") == .userOnly)
    }

    @Test func theUserOnlyCapsuleCarriesOnlyWhatThePersonTyped() {
        let (capsule, omitted) = Handoff.render(.userOnly, header: header, events: events)
        #expect(capsule.contains("### User message 1\n\nBuild the feature"))
        #expect(capsule.contains("### User message 2\n\nKeep the old terminal open"))
        #expect(!capsule.contains("Secret.swift") && !capsule.contains("let key"))
        #expect(capsule.contains("- Git repository: not detected"))
        #expect(capsule.contains("- Events included: 2.") && capsule.contains("- Events omitted: 3."))
        #expect(omitted == 3)
    }

    @Test func theFullCapsuleStillCarriesTheConversation() {
        let (capsule, _) = Handoff.render(.full, header: header, events: events)
        #expect(capsule.contains("## Recent conversation"))
        #expect(capsule.contains("Edited Sources/Secret.swift"))
    }

    @Test func userMessagesOverTheBudgetAreLeftOut() {
        let long = String(repeating: "a", count: Handoff.draftCharacterLimit / 2)
        let many = [Handoff.Event(.user, long), Handoff.Event(.user, long), Handoff.Event(.user, "short")]
        let (capsule, omitted) = Handoff.render(.userOnly, header: header, events: many)
        #expect(capsule.count <= Handoff.draftCharacterLimit)
        #expect(capsule.contains("### User message 3\n\nshort"))
        #expect(omitted == 1)
    }

    @Test func preparingWithTheUserOnlyScopeLeavesTheAssistantOut() throws {
        let base = FileManager.default.temporaryDirectory.appending(path: "alethe-handoff-scope-\(UUID().uuidString)")
        let home = base.appending(path: "home").path, repo = base.appending(path: "repo").path
        try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let folder = "\(home)/.claude/projects/\(ClaudeSessions.projectFolderName(for: repo))"
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let lines = [
            #"{"type":"user","message":{"content":"Fix the login"}}"#,
            #"{"type":"assistant","message":{"content":[{"type":"text","text":"Edited Auth.swift"}]}}"#,
        ]
        try Data(lines.joined(separator: "\n").utf8).write(to: URL(filePath: "\(folder)/s1.jsonl"))
        let request = Handoff.Request(source: .claude, target: .codex, sessionID: "s1", cwd: repo, scope: .userOnly,
                                      homeDirectory: home)
        guard case .success(let draft) = Handoff.prepare(request) else {
            Issue.record("no draft")
            return
        }
        #expect(draft.content.contains("Fix the login"))
        #expect(!draft.content.contains("Auth.swift"))
    }
}
