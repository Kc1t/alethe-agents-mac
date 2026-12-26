import AletheGit
import Foundation

public enum CommitSuggestError: Error, Equatable, Sendable {
    case invalidModel
    case invalidAgent
    case notFound(agent: String)
    case nothingToCommit
    case failed
    case timeout
}

public enum CommitSuggest {
    public static let maxDiffCharacters = 40_000
    public static let recentSubjects = 12
    public static let timeout: Duration = .seconds(90)

    public static let instructions = """
    Write a git commit message for the change below. Match the style of the recent commit subjects listed \
    (language, conventional-commit prefix, casing). Reply with only the message: an imperative subject line \
    of at most 72 characters, then, only if the change needs explaining, a blank line and a short body \
    wrapped at 72 characters. No code fences, no quotes, no commentary.
    """

    public static func suggest(repository: GitRepository, engine: CommitSuggestEngine, program: URL,
                               environment: [String: String],
                               timeout: Duration = CommitSuggest.timeout) async throws(CommitSuggestError) -> String {
        guard let context = await changeContext(repository) else { throw .nothingToCommit }
        let output = FileManager.default.temporaryDirectory
            .appending(path: "alethe-commit-\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString).txt")
        let launchArguments = try arguments(engine, output: output)
        let request = CommitSuggestRunner.Request(
            program: program, arguments: launchArguments, input: instructions + "\n\n" + context,
            directory: repository.root, environment: environment, outputFile: output, timeout: timeout)
        let reply = try await CommitSuggestRunner.run(request)
        let message = cleanMessage(reply)
        guard !message.isEmpty else { throw .failed }
        return message
    }

    public static func changeContext(_ repository: GitRepository) async -> String? {
        var diff = await text(repository, ["diff", "--cached", "--no-color"])
        if trimmed(diff).isEmpty { diff = await text(repository, ["diff", "--no-color"]) }
        let untracked = await text(repository, ["ls-files", "--others", "--exclude-standard"])
        guard !trimmed(diff).isEmpty || !trimmed(untracked).isEmpty else { return nil }
        let subjects = await text(repository, ["log", "-n", "\(recentSubjects)", "--pretty=%s"])
        var context = "Recent commit subjects:\n\(trimmed(subjects))\n"
        if !trimmed(untracked).isEmpty { context += "\nNew files:\n\(trimmed(untracked))\n" }
        context += "\nDiff:\n" + truncated(diff, max: maxDiffCharacters)
        return context
    }

    public static func arguments(_ engine: CommitSuggestEngine, output: URL) throws(CommitSuggestError) -> [String] {
        guard isValidOption(engine.model), isValidOption(engine.effort) else { throw .invalidModel }
        if engine.agent == "claude" { return claudeArguments(engine) }
        if engine.agent == "codex" { return codexArguments(engine, output: output) }
        throw .invalidAgent
    }

    public static func cleanMessage(_ raw: String) -> String {
        let fenced = trimmed(raw)
        let opened = dropping("```", from: fenced, atStart: true)
        let closed = trimmed(dropping("```", from: opened, atStart: false))
        let unquoted = dropping("\"", from: dropping("\"", from: closed, atStart: true), atStart: false)
        return trimmed(unquoted)
    }

    public static func truncated(_ text: String, max: Int) -> String {
        guard text.unicodeScalars.count > max else { return text }
        var cut = String.UnicodeScalarView()
        cut.append(contentsOf: text.unicodeScalars.prefix(max))
        return String(cut) + "\n[diff truncated]"
    }

    public static func isValidOption(_ value: String) -> Bool {
        let allowed = Set(".-_:[]")
        return !value.hasPrefix("-") && value.allSatisfy { character in
            (character.isASCII && (character.isLetter || character.isNumber)) || allowed.contains(character)
        }
    }

    private static func claudeArguments(_ engine: CommitSuggestEngine) -> [String] {
        var arguments = ["-p", "--output-format", "text", "--no-session-persistence"]
        if !engine.model.isEmpty { arguments += ["--model", engine.model] }
        if !engine.effort.isEmpty { arguments += ["--effort", engine.effort] }
        return arguments
    }

    private static func codexArguments(_ engine: CommitSuggestEngine, output: URL) -> [String] {
        var arguments = ["exec", "--ephemeral", "--skip-git-repo-check", "--sandbox", "read-only", "--color", "never"]
        arguments += ["-o", output.path(percentEncoded: false)]
        if !engine.model.isEmpty { arguments += ["-m", engine.model] }
        if !engine.effort.isEmpty { arguments += ["-c", "model_reasoning_effort=\"\(engine.effort)\""] }
        return arguments + ["-"]
    }

    private static func text(_ repository: GitRepository, _ arguments: [String]) async -> String {
        (try? await repository.run(arguments).text) ?? ""
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func dropping(_ token: String, from text: String, atStart: Bool) -> String {
        var rest = Substring(text)
        while atStart ? rest.hasPrefix(token) : rest.hasSuffix(token) {
            rest = atStart ? rest.dropFirst(token.count) : rest.dropLast(token.count)
        }
        return String(rest)
    }
}
