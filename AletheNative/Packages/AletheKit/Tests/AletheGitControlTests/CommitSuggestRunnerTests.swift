@testable import AletheGit
@testable import AletheGitControl
import Foundation
import Testing

private func script(_ body: String, in folder: DiscoveryFolder) throws -> URL {
    let file = folder.url.appending(path: "fake-agent-\(UUID().uuidString).sh")
    try ("#!/bin/sh\n" + body + "\n").write(to: file, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    return file
}

private func request(_ program: URL, _ arguments: [String] = [], input: String = "prompt",
                     folder: DiscoveryFolder, output: URL? = nil,
                     environment: [String: String] = ["PATH": "/usr/bin:/bin"],
                     timeout: Duration = .seconds(20)) -> CommitSuggestRunner.Request {
    CommitSuggestRunner.Request(program: program, arguments: arguments, input: input, directory: folder.url,
                                environment: environment, outputFile: output, timeout: timeout)
}

private func childPID(_ file: URL) -> pid_t {
    let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    return pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
}

private func stopped(_ pid: pid_t) async -> Bool {
    guard pid > 0 else { return false }
    for _ in 0..<50 {
        if kill(pid, 0) != 0 { return true }
        try? await Task.sleep(for: .milliseconds(100))
    }
    return false
}

@Suite struct CommitSuggestRunnerTests {
    @Test func feedsThePromptOnStdinAndReturnsStdout() async throws {
        let folder = try DiscoveryFolder()
        defer { folder.remove() }
        let program = try script(#"read line; printf 'got %s in %s' "$line" "$(basename "$(pwd)")""#, in: folder)
        let answer = try await CommitSuggestRunner.run(request(program, input: "hello\n", folder: folder))
        #expect(answer == "got hello in \(folder.url.lastPathComponent)")
    }

    @Test func prefersTheOutputFileWhenTheAgentWroteOne() async throws {
        let folder = try DiscoveryFolder()
        defer { folder.remove() }
        let output = folder.url.appending(path: "out.txt")
        let program = try script(#"cat > /dev/null; printf 'from file' > "$2"; printf 'from stdout'"#, in: folder)
        let answer = try await CommitSuggestRunner.run(request(program, ["-o", output.path], folder: folder,
                                                               output: output))
        #expect(answer == "from file")
        #expect(!FileManager.default.fileExists(atPath: output.path))
        let empty = try script(#"cat > /dev/null; : > "$2"; printf 'from stdout'"#, in: folder)
        let fallback = try await CommitSuggestRunner.run(request(empty, ["-o", output.path], folder: folder,
                                                                 output: output))
        #expect(fallback == "from stdout")
    }

    @Test func failsWhenTheAgentExitsWithAnError() async throws {
        let folder = try DiscoveryFolder()
        defer { folder.remove() }
        let program = try script("cat > /dev/null; echo nope; exit 3", in: folder)
        await #expect(throws: CommitSuggestError.failed) {
            try await CommitSuggestRunner.run(request(program, folder: folder))
        }
    }

    @Test func stopsAnAgentThatTakesTooLong() async throws {
        let folder = try DiscoveryFolder()
        defer { folder.remove() }
        let program = try script("exec sleep 30", in: folder)
        let started = ContinuousClock.now
        await #expect(throws: CommitSuggestError.timeout) {
            try await CommitSuggestRunner.run(request(program, folder: folder, timeout: .milliseconds(300)))
        }
        #expect(ContinuousClock.now - started < .seconds(10))
    }

    @Test func stopsTheWholeAgentTreeAtTheTimeout() async throws {
        let folder = try DiscoveryFolder()
        defer { folder.remove() }
        let pidFile = folder.url.appending(path: "child.pid")
        let program = try script(#"sleep 60 & echo $! > "$PID_FILE"; wait"#, in: folder)
        let environment = ["PATH": "/usr/bin:/bin", "PID_FILE": pidFile.path]
        let started = ContinuousClock.now
        await #expect(throws: CommitSuggestError.timeout) {
            try await CommitSuggestRunner.run(request(program, folder: folder, environment: environment,
                                                      timeout: .milliseconds(500)))
        }
        #expect(ContinuousClock.now - started < .seconds(5))
        #expect(await stopped(childPID(pidFile)), "the background child is stopped with the agent")
    }

    @Test func returnsAtTheTimeoutWhenALeftoverChildHoldsTheOutput() async throws {
        let folder = try DiscoveryFolder()
        defer { folder.remove() }
        let pidFile = folder.url.appending(path: "child.pid")
        let program = try script(#"cat > /dev/null; sleep 60 & echo $! > "$PID_FILE"; exit 0"#, in: folder)
        let environment = ["PATH": "/usr/bin:/bin", "PID_FILE": pidFile.path]
        let started = ContinuousClock.now
        await #expect(throws: CommitSuggestError.timeout) {
            try await CommitSuggestRunner.run(request(program, folder: folder, environment: environment,
                                                      timeout: .milliseconds(500)))
        }
        #expect(ContinuousClock.now - started < .seconds(5))
        #expect(await stopped(childPID(pidFile)), "a child left holding stdout is stopped too")
    }

    @Test func dropsThePlannerMarkerFromTheEnvironment() async throws {
        let folder = try DiscoveryFolder()
        defer { folder.remove() }
        let program = try script(#"cat > /dev/null; printf '%s|%s' "${ALETHE_PLANNER:-none}" "$KEEP""#, in: folder)
        let environment = ["PATH": "/usr/bin:/bin", "ALETHE_PLANNER": "1", "KEEP": "yes"]
        let answer = try await CommitSuggestRunner.run(request(program, folder: folder, environment: environment))
        #expect(answer == "none|yes")
    }

    @Test func suggestsACleanMessageFromTheRepositoryChange() async throws {
        let folder = try DiscoveryFolder()
        defer { folder.remove() }
        try await folder.repository("", commit: true)
        try "changed\n".write(to: folder.url.appending(path: "README.md"), atomically: true, encoding: .utf8)
        let prompt = folder.url.appending(path: "prompt.txt")
        let program = try script(#"cat > "$PROMPT_FILE"; printf '```\n"feat: describe the change"\n```\n'"#,
                                 in: folder)
        let repository = GitRepository(root: folder.url, runner: DiscoveryFolder.runner)
        let message = try await CommitSuggest.suggest(
            repository: repository, engine: .fallback, program: program,
            environment: ["PATH": "/usr/bin:/bin", "PROMPT_FILE": prompt.path])
        #expect(message == "feat: describe the change")
        let sent = try String(contentsOf: prompt, encoding: .utf8)
        #expect(sent.hasPrefix(CommitSuggest.instructions + "\n\nRecent commit subjects:\ninitial\n"))
        #expect(sent.contains("+changed"))
    }

    @Test func anEmptyReplyIsAFailure() async throws {
        let folder = try DiscoveryFolder()
        defer { folder.remove() }
        try await folder.repository("", commit: true)
        try "changed\n".write(to: folder.url.appending(path: "README.md"), atomically: true, encoding: .utf8)
        let program = try script(#"cat > /dev/null; printf '```\n```'"#, in: folder)
        let repository = GitRepository(root: folder.url, runner: DiscoveryFolder.runner)
        await #expect(throws: CommitSuggestError.failed) {
            try await CommitSuggest.suggest(repository: repository, engine: .fallback, program: program,
                                            environment: ["PATH": "/usr/bin:/bin"])
        }
    }
}
