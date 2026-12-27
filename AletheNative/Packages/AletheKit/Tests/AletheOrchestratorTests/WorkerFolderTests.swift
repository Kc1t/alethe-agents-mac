import AletheGit
import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private let gitEnvironment = ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"]

private func temporaryDirectory(_ tag: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "alethe-folder-\(tag)-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@discardableResult
private func git(_ arguments: [String], in folder: URL) throws -> String {
    let process = Process()
    process.executableURL = URL(filePath: "/usr/bin/env")
    process.arguments = ["git"] + arguments
    process.currentDirectoryURL = folder
    process.environment = ProcessInfo.processInfo.environment.merging(gitEnvironment) { _, new in new }
    let output = Pipe()
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    try process.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        throw GitError.commandFailed(exitCode: process.terminationStatus, stderr: "")
    }
    return String(bytes: data, encoding: .utf8) ?? ""
}

private func seededRepository(_ tag: String) throws -> URL {
    let folder = try temporaryDirectory(tag)
    try git(["init", "-q"], in: folder)
    try git(["config", "user.email", "lab@example.com"], in: folder)
    try git(["config", "user.name", "lab"], in: folder)
    try "seed".write(to: folder.appending(path: "seed.txt"), atomically: true, encoding: .utf8)
    try git(["add", "-A"], in: folder)
    try git(["commit", "-qm", "seed"], in: folder)
    return folder
}

private func removeRepository(_ folder: URL) {
    if let listed = try? git(["worktree", "list", "--porcelain"], in: folder) {
        for entry in GitWorktrees.parsePorcelain(listed).dropFirst() {
            _ = try? git(["worktree", "remove", "--force", entry.path], in: folder)
        }
    }
    try? FileManager.default.removeItem(at: folder)
}

private func makeCore() -> OrchestratorCore {
    OrchestratorCore(configuration: .init(
        launchers: WorkerLaunchers(),
        uncommittedDiff: { _ in nil },
        terminationGrace: .milliseconds(500),
        worktrees: GitWorktrees(runner: GitRunner(environment: gitEnvironment))
    ))
}

private func refusal(_ operation: () async throws -> OrderedJSON) async -> String? {
    do {
        _ = try await operation()
        return nil
    } catch {
        return (error as? OrchestratorToolError)?.message ?? "\(error)"
    }
}

private func planner(_ fields: OrderedJSON) throws -> Planner {
    try #require(Planner(json: fields))
}

@Suite(.timeLimit(.minutes(1))) struct WorkerFolderTests {
    @Test func aPlannerWithoutCwdDelegatesIntoItsOwnTerminalFolder() async throws {
        let folder = try temporaryDirectory("planner")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore()
        let first = try planner(["id": "p", "label": "lead", "agent": "claude", "cwd": .string(folder.path)])
        await core.registerPlanner(first)
        await core.registerPlanner(try planner(["id": "p", "label": "lead", "agent": "claude"]))
        _ = try await core.callTool(name: "alethe_delegate", arguments: ["tasks": ["x"]], planner: "p")
        #expect(await core.snapshot().jobs.first?.cwd == folder.path)

        let unknown = await refusal {
            try await core.callTool(name: "alethe_delegate", arguments: ["tasks": ["x"]], planner: "unknown-planner")
        }
        #expect(unknown?.contains("cwd is required") == true, "got: \(unknown ?? "success")")
        let empty = await refusal {
            try await core.callTool(name: "alethe_delegate", arguments: ["tasks": []], planner: "unknown-planner")
        }
        #expect(empty == "tasks must contain at least one instruction")
        await core.shutdown()
    }

    @Test func aPlannersFolderSurvivesARoundTrip() throws {
        let fields: OrderedJSON = ["id": "p", "label": "lead", "agent": "codex", "cwd": "/tmp/project"]
        #expect(try planner(fields).json == fields)
        let without: OrderedJSON = ["id": "p", "label": "lead", "agent": "codex"]
        #expect(try planner(without).json == without)
        let second: OrderedJSON = ["id": "q", "label": "lead", "agent": "codex"]
        let file = OrchestratorJobsFile(planners: [try planner(fields), try planner(second).placed(in: "/tmp/other")])
        let restored = try #require(OrchestratorJobsFile(json: file.json))
        #expect(restored.planners.map(\.cwd) == ["/tmp/project", "/tmp/other"])
    }

    @Test func readOnlyMustBeTrueOrFalse() async throws {
        let folder = try temporaryDirectory("readonly")
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = makeCore()
        for value: OrderedJSON in ["yes", 1] {
            let refused = await refusal {
                try await core.callTool(name: "alethe_delegate", arguments: [
                    "tasks": ["x"], "cwd": .string(folder.path), "readOnly": value,
                ], planner: nil)
            }
            #expect(refused == "readOnly must be true or false, got \(value.compactRendered())")
        }
        #expect(await core.snapshot().jobs.isEmpty, "no worker starts on a readOnly that is not a boolean")
        _ = try await core.callTool(name: "alethe_delegate", arguments: [
            "tasks": ["x"], "cwd": .string(folder.path), "readOnly": .null,
        ], planner: nil)
        #expect(await core.job("job-01")?.sandbox == Job.defaultSandbox)
        await core.shutdown()
    }

    @Test func aRestartedAppDoesNotCollideWithItsEarlierWorktrees() async throws {
        let repo = try seededRepository("suffix")
        defer { removeRepository(repo) }
        var paths: [String] = []
        for _ in 0..<2 {
            let core = makeCore()
            let delegated = try await core.callTool(name: "alethe_delegate", arguments: [
                "tasks": ["one"], "cwd": .string(repo.path), "isolate": true,
            ], planner: nil)
            let path = delegated.objectValue?["jobs"]?.arrayValue?.first?.objectValue?["worktree"]?.stringValue
            paths.append(try #require(path, "\(delegated)"))
            await core.shutdown()
        }
        #expect(Set(paths).count == 2, "\(paths)")
        for path in paths {
            let name = URL(filePath: path).lastPathComponent
            #expect(name.range(of: #"^job-01-[0-9a-f]{6}$"#, options: .regularExpression) != nil, "\(path)")
            try git(["rev-parse", "--verify", "refs/heads/alethe/agent-\(name)"], in: repo)
        }
    }
}
