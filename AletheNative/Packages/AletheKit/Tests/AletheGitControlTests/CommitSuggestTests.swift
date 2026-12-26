@testable import AletheGit
@testable import AletheGitControl
import Foundation
import Testing

@Suite struct CommitSuggestTextTests {
    @Test func stripsFencesAndQuotesFromTheReply() {
        #expect(CommitSuggest.cleanMessage("```\nfix: a\n```\n") == "fix: a")
        #expect(CommitSuggest.cleanMessage("\"feat: b\"") == "feat: b")
        #expect(CommitSuggest.cleanMessage("  ``````\n\"\"chore: c\"\"\n```  ") == "chore: c")
        #expect(CommitSuggest.cleanMessage("feat: d\n\nWhy it matters.") == "feat: d\n\nWhy it matters.")
    }

    @Test func marksACutDiff() {
        #expect(CommitSuggest.truncated(String(repeating: "x", count: 50), max: 10) == "xxxxxxxxxx\n[diff truncated]")
        #expect(CommitSuggest.truncated("short", max: 10) == "short")
        #expect(CommitSuggest.maxDiffCharacters == 40_000)
    }

    @Test func instructionsMatchWindows() {
        #expect(CommitSuggest.instructions.hasPrefix("Write a git commit message for the change below."))
        #expect(CommitSuggest.instructions.hasSuffix("No code fences, no quotes, no commentary."))
        #expect(CommitSuggest.timeout == .seconds(90))
    }
}

@Suite struct CommitSuggestArgumentsTests {
    private let output = URL(filePath: "/nonexistent-alethe/out.txt")

    @Test func buildsCheapHeadlessRunsForEachAgent() throws {
        let claude = try CommitSuggest.arguments(CommitSuggestEngine(agent: "claude", model: "haiku", effort: ""),
                                                 output: output)
        #expect(claude == ["-p", "--output-format", "text", "--no-session-persistence", "--model", "haiku"])
        let effort = try CommitSuggest.arguments(CommitSuggestEngine(agent: "claude", model: "", effort: "low"),
                                                 output: output)
        #expect(effort == ["-p", "--output-format", "text", "--no-session-persistence", "--effort", "low"])
        let codex = try CommitSuggest.arguments(CommitSuggestEngine(agent: "codex", model: "gpt-5-mini", effort: "low"),
                                                output: output)
        #expect(codex == ["exec", "--ephemeral", "--skip-git-repo-check", "--sandbox", "read-only",
                          "--color", "never", "-o", output.path(percentEncoded: false), "-m", "gpt-5-mini",
                          "-c", "model_reasoning_effort=\"low\"", "-"])
    }

    @Test func rejectsOptionsSmuggledInAsAModel() {
        #expect(throws: CommitSuggestError.invalidModel) {
            try CommitSuggest.arguments(CommitSuggestEngine(agent: "claude", model: "--dangerously-skip-permissions",
                                                            effort: ""), output: output)
        }
        #expect(throws: CommitSuggestError.invalidModel) {
            try CommitSuggest.arguments(CommitSuggestEngine(agent: "codex", model: "a b", effort: ""), output: output)
        }
        #expect(throws: CommitSuggestError.invalidAgent) {
            try CommitSuggest.arguments(CommitSuggestEngine(agent: "rm", model: "", effort: ""), output: output)
        }
        #expect(CommitSuggest.isValidOption("claude-sonnet-4-5[1m]"))
        #expect(CommitSuggest.isValidOption("gpt-5.1:codex_mini"))
        #expect(CommitSuggest.isValidOption(""))
        #expect(!CommitSuggest.isValidOption("-m"))
        #expect(!CommitSuggest.isValidOption("modèle"))
    }
}

@Suite struct CommitSuggestEngineTests {
    @Test func defaultsToHaikuOnClaude() {
        #expect(CommitSuggestEngine.read(nil) == CommitSuggestEngine(agent: "claude", model: "haiku", effort: ""))
        #expect(CommitSuggestEngine.read(Data("5".utf8)) == .fallback)
        #expect(CommitSuggestEngine.efforts == ["", "low", "medium", "high"])
        #expect(CommitSuggestEngine.agents == ["claude", "codex"])
    }

    @Test func readsLikeWindows() {
        let codex = CommitSuggestEngine.read(Data(#"{"agent":"codex"}"#.utf8))
        #expect(codex == CommitSuggestEngine(agent: "codex", model: "", effort: ""))
        let odd = CommitSuggestEngine.read(Data(#"{"agent":"other","model":5,"effort":"high"}"#.utf8))
        #expect(odd == CommitSuggestEngine(agent: "claude", model: "haiku", effort: "high"))
    }

    @Test func roundTripsInTheWindowsShape() throws {
        let engine = CommitSuggestEngine(agent: "codex", model: "gpt-5-mini", effort: "medium")
        let object = try #require(try JSONSerialization.jsonObject(with: engine.encoded) as? [String: String])
        #expect(object == ["agent": "codex", "model": "gpt-5-mini", "effort": "medium"])
        #expect(CommitSuggestEngine.read(engine.encoded) == engine)
    }

    @Test func switchingAgentResetsModelAndEffort() {
        let engine = CommitSuggestEngine(agent: "claude", model: "opus", effort: "high")
        #expect(engine.switching(to: "codex") == CommitSuggestEngine(agent: "codex", model: "", effort: ""))
        #expect(engine.switching(to: "claude") == engine)
        #expect(CommitSuggestEngine(agent: "codex", model: "x", effort: "").switching(to: "claude").model == "haiku")
    }
}

@Suite struct CommitSuggestContextTests {
    @Test func prefersTheStagedDiffAndListsNewFilesAndSubjects() async throws {
        let base = try DiscoveryFolder()
        defer { base.remove() }
        try await base.repository("", commit: true)
        try "staged change\n".write(to: base.url.appending(path: "README.md"), atomically: true, encoding: .utf8)
        try await base.git("", "add", "README.md")
        try "loose\n".write(to: base.url.appending(path: "other.txt"), atomically: true, encoding: .utf8)
        let repository = GitRepository(root: base.url, runner: DiscoveryFolder.runner)
        let context = try #require(await CommitSuggest.changeContext(repository))
        #expect(context.hasPrefix("Recent commit subjects:\ninitial\n"))
        #expect(context.contains("\nNew files:\nother.txt\n"))
        #expect(context.contains("\nDiff:\ndiff --git a/README.md b/README.md"))
        #expect(context.contains("+staged change"))
    }

    @Test func fallsBackToTheWorkingTreeDiff() async throws {
        let base = try DiscoveryFolder()
        defer { base.remove() }
        try await base.repository("", commit: true)
        try "edited\n".write(to: base.url.appending(path: "README.md"), atomically: true, encoding: .utf8)
        let repository = GitRepository(root: base.url, runner: DiscoveryFolder.runner)
        let context = try #require(await CommitSuggest.changeContext(repository))
        #expect(context.contains("+edited"))
        #expect(!context.contains("New files:"))
    }

    @Test func nothingToDescribeWithoutChanges() async throws {
        let base = try DiscoveryFolder()
        defer { base.remove() }
        try await base.repository("", commit: true)
        let repository = GitRepository(root: base.url, runner: DiscoveryFolder.runner)
        #expect(await CommitSuggest.changeContext(repository) == nil)
        await #expect(throws: CommitSuggestError.nothingToCommit) {
            try await CommitSuggest.suggest(repository: repository, engine: .fallback,
                                            program: URL(filePath: "/bin/cat"), environment: [:])
        }
    }
}
