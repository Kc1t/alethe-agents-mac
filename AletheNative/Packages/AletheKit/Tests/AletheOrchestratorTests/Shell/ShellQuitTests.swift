import AletheIntegrations
@testable import AletheOrchestrator
import Darwin
import Foundation
import Testing

private func folder() throws -> String {
    let url = FileManager.default.temporaryDirectory.appending(path: "alethe-shell-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url.path(percentEncoded: false)
}

private func isAlive(_ pid: pid_t) -> Bool { Darwin.kill(pid, 0) == 0 }

private func gone(_ pid: pid_t, within limit: Duration) async -> Bool {
    let deadline = ContinuousClock.now + limit
    while isAlive(pid), ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(50)) }
    return !isAlive(pid)
}

@Suite(.timeLimit(.minutes(1))) struct ShellQuitTests {
    @Test func aShellRunsOnATerminalSoItsOutputIsNotHeldBack() async throws {
        let cwd = try folder()
        defer { try? FileManager.default.removeItem(atPath: cwd) }
        let core = OrchestratorCore(configuration: .init(shellHost: ProcessShellHost(shell: "/bin/sh")))
        let command = "if [ -t 1 ]; then echo on-a-terminal; else echo on-a-pipe; fi"
        _ = try await core.openShell(command: command, name: nil, cwd: cwd, planner: nil)
        let ended = try #require(await listedShell(core, "shell-01", settlingAt: .exited))
        #expect(ended.lastOutput.contains("on-a-terminal"), "\(ended.lastOutput)")
    }

    @Test func quittingEndsWhatAShellLeftRunningAfterItsCommandExited() async throws {
        let cwd = try folder()
        defer { try? FileManager.default.removeItem(atPath: cwd) }
        let host = ProcessShellHost(shell: "/bin/sh", grace: .milliseconds(300))
        let core = OrchestratorCore(configuration: .init(shellHost: host))
        let command = "nohup sleep 30 >/dev/null 2>&1 & echo $! > child.pid; sleep 0.5"
        _ = try await core.openShell(command: command, name: nil, cwd: cwd, planner: nil)
        _ = try #require(await listedShell(core, "shell-01", settlingAt: .exited))
        let written = try String(contentsOfFile: cwd + "/child.pid", encoding: .utf8)
        let child = try #require(pid_t(written.trimmingCharacters(in: .whitespacesAndNewlines)))
        defer { Darwin.kill(child, SIGKILL) }
        #expect(isAlive(child), "the command left a process behind")

        await core.shutdown()
        #expect(await gone(child, within: .seconds(5)), "quitting stops everything the host still holds")
    }
}
