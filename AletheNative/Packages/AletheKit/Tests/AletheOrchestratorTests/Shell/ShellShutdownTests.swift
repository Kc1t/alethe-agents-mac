import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private func until(_ condition: @escaping @Sendable () async -> Bool) async {
    let deadline = ContinuousClock.now + .seconds(5)
    while ContinuousClock.now < deadline, await !condition() { try? await Task.sleep(for: .milliseconds(5)) }
}

@Suite(.timeLimit(.minutes(1))) struct ShellShutdownTests {
    @Test func noShellStartsOnceShutdownHasBegun() async throws {
        let host = FakeShellHost()
        let core = shellCore(host)
        _ = try await openNpm(core)
        await core.shutdown()

        let opened = try await callShellTool(core, "alethe_open_shell", ["command": "cargo watch", "cwd": "/app"])
        #expect(opened["error"] == "error: the orchestrator is shutting down", "\(opened)")
        await #expect(throws: OrchestratorToolError("the orchestrator is shutting down")) {
            try await core.restartShell("shell-01")
        }
        #expect(await host.calls.filter { $0.hasPrefix("open ") }.count == 1)
    }

    @Test func aRestartStillStoppingWhenShutdownBeginsNeverStartsAgain() async throws {
        let host = FakeShellHost()
        let core = shellCore(host)
        _ = try await openNpm(core)
        await host.holdStops(true)
        let restart = Task { try await core.restartShell("shell-01") }
        await until { await host.calls.contains("stop shell-01") }
        let shutdown = Task { await core.shutdown() }
        await until { await host.calls.contains("close") }
        await host.holdStops(false)
        await shutdown.value

        await #expect(throws: OrchestratorToolError("the orchestrator is shutting down")) { try await restart.value }
        let calls = await host.calls
        #expect(!calls.contains("open shell-01 run=2 npm run dev @ /app"), "\(calls)")
        #expect(await listedShell(core, "shell-01")?.status == .stopped)
    }

    @Test func takingTheHostAwayEndsItsShellsAndTurnsTheToolsOff() async throws {
        let host = FakeShellHost()
        let core = shellCore(host)
        _ = try await openNpm(core)
        await host.prints("ready on :3000\n")
        await core.useShellHost(nil)

        #expect(await !core.hasShellHost)
        let ended = try #require(await listedShell(core, "shell-01"))
        #expect(ended.status == .stopped)
        #expect(ended.lastOutput == "ready on :3000")
        #expect(await host.calls.suffix(2) == ["stop shell-01", "close"])
        let opened = try await openNpm(core)
        #expect(opened["error"] == "error: shells are not available in this build", "\(opened)")

        await core.useShellHost(FakeShellHost())
        #expect(await core.hasShellHost)
        #expect(try await openNpm(core)["shellId"] == "shell-02")
    }

    @Test func quittingWaitsForShellsStillBeingEndedAfterTheHostWasTakenAway() async throws {
        let host = FakeShellHost()
        let core = shellCore(host)
        _ = try await openNpm(core)
        await host.holdStops(true)
        let detach = Task { await core.useShellHost(nil) }
        await until { await host.calls.contains("close") }
        let quit = Task {
            await core.shutdown()
            return await host.holdsStops
        }
        try await Task.sleep(for: .milliseconds(100))
        await host.holdStops(false)
        #expect(await quit.value == false, "quitting returns only once the host has let go of its shells")
        await detach.value
    }

    @Test func aSecondHostDoesNotReplaceTheOneInUse() async throws {
        let host = FakeShellHost()
        let core = shellCore(host)
        _ = try await openNpm(core)
        await core.useShellHost(FakeShellHost())
        #expect(await listedShell(core, "shell-01")?.status == .running)
        _ = try await core.stopShell("shell-01")
        #expect(await host.calls.last == "stop shell-01")
    }

    @Test func shellsSearchTheSameFoldersAsWorkers() {
        let base = ["PATH": "/usr/bin:/bin", "HOME": "/Users/me"]
        let folders = ["/usr/bin", "/bin", "", "/Users/me/.nvm/versions/node/v22.1.0/bin", "/usr/bin"]
        let environment = OrchestratorShells.environment(base, searchDirectories: folders)
        #expect(environment["PATH"] == "/usr/bin:/bin:/Users/me/.nvm/versions/node/v22.1.0/bin")
        #expect(environment["HOME"] == "/Users/me")
        #expect(OrchestratorShells.environment(base, searchDirectories: [])["PATH"] == "/usr/bin:/bin")
    }
}
