import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private func error(_ reply: OrderedJSONObject) -> String { reply["error"]?.stringValue ?? "" }

@Suite(.timeLimit(.minutes(1))) struct ShellToolTests {
    @Test func openingAShellStartsItAndListsIt() async throws {
        let host = FakeShellHost()
        let core = shellCore(host)
        let opened = try await openNpm(core)
        #expect(opened["shellId"] == "shell-01", "\(opened)")
        #expect(opened["status"] == "running", "\(opened)")
        #expect(opened["reused"] == nil, "\(opened)")
        #expect(await host.calls == ["open shell-01 run=1 npm run dev @ /app"])
        let listed = try #require(await listedShell(core, "shell-01"))
        #expect(listed.name == "npm")
        #expect(listed.json.objectValue?["ptyId"] == "orchestrator-shell-01")
    }

    @Test func aShellThatFailsToOpenLeavesNothingBehind() async throws {
        let core = shellCore(FakeShellHost(refusesOpen: true))
        let opened = try await openNpm(core)
        #expect(error(opened).contains("does not exist"), "\(opened)")
        #expect(await core.snapshot().shells.isEmpty)
    }

    @Test func withoutAHostTheShellToolsAreRefused() async throws {
        let opened = try await openNpm(OrchestratorCore())
        #expect(error(opened) == "error: shells are not available in this build", "\(opened)")
    }

    @Test func anEmptyCommandIsRefusedAndANameIsTrimmed() async throws {
        let core = shellCore()
        let empty = try await callShellTool(core, "alethe_open_shell", ["command": "   ", "cwd": "/app"])
        #expect(error(empty) == "error: command is empty", "\(empty)")
        let named = try await callShellTool(core, "alethe_open_shell",
                                            ["command": "docker compose up", "cwd": "/app", "name": "  db "])
        #expect(named["name"] == "db", "\(named)")
    }

    @Test func withoutCwdTheShellStartsInThePlannersFolder() async throws {
        let host = FakeShellHost()
        let core = shellCore(host)
        await core.registerPlanner(Planner(id: "p", label: "lead", agent: "claude", cwd: "/repo"))
        let opened = try await callShellTool(core, "alethe_open_shell", ["command": "npm run dev"], planner: "p")
        #expect(opened["cwd"] == "/repo", "\(opened)")
        #expect(await host.calls == ["open shell-01 run=1 npm run dev @ /repo"])
    }

    @Test func theOutputIsTheCleanTail() async throws {
        let host = FakeShellHost()
        let core = shellCore(host)
        _ = try await openNpm(core)
        await host.prints("\u{1b}[32mcompiled\u{1b}[0m\r\nlistening on :3000\r\n")
        let read = try await callShellTool(core, "alethe_shell_output", ["shellId": "shell-01", "lines": 1])
        #expect(read["output"] == "listening on :3000", "\(read)")
        #expect(read["status"] == "running", "\(read)")
        #expect(read["exitCode"] == OrderedJSON.null, "\(read)")
    }

    @Test func anUnknownShellIsRefused() async throws {
        let read = try await callShellTool(shellCore(), "alethe_shell_output", ["shellId": "shell-99"])
        #expect(error(read).contains("unknown shell"), "\(read)")
    }

    @Test func anExitReportMarksTheShellExitedAndKeepsWhatItPrinted() async throws {
        let host = FakeShellHost()
        let core = shellCore(host)
        _ = try await openNpm(core)
        await host.prints("Error: port 3000 is taken\r\n")
        await host.exit("shell-01", code: 1)
        let exited = try #require(await listedShell(core, "shell-01", settlingAt: .exited))
        #expect(exited.status == .exited)
        #expect(exited.exitCode == 1)

        await host.prints("")
        let read = try await callShellTool(core, "alethe_shell_output", ["shellId": "shell-01"])
        #expect(read["output"] == "Error: port 3000 is taken", "\(read)")
        #expect(read["exitCode"] == 1, "\(read)")
    }

    @Test func anExitReportFromAnEarlierRunIsIgnored() async throws {
        let core = shellCore()
        _ = try await openNpm(core)
        await core.shellExited("shell-01", run: 0, code: 1)
        #expect(await listedShell(core, "shell-01")?.status == .running)
    }

    @Test func stoppingAShellIgnoresTheExitItsOwnStopCauses() async throws {
        let host = FakeShellHost()
        let core = shellCore(host)
        _ = try await openNpm(core)
        let stopped = try await core.stopShell("shell-01")
        #expect(stopped.objectValue?["status"] == "stopped", "\(stopped)")
        await core.shellExited("shell-01", run: 1, code: 130)
        #expect(await listedShell(core, "shell-01")?.status == .stopped)
        #expect(await host.calls.contains("stop shell-01"))
        await #expect(throws: OrchestratorToolError("shell-01 is not running")) {
            try await core.stopShell("shell-01")
        }
    }

    @Test func restartingRunsTheSameCommandAgainAsANewRun() async throws {
        let host = FakeShellHost()
        let core = shellCore(host)
        _ = try await openNpm(core)
        await host.exit("shell-01", code: 1)
        _ = await listedShell(core, "shell-01", settlingAt: .exited)
        _ = try await core.restartShell("shell-01")

        let calls = await host.calls
        #expect(calls.contains("stop shell-01"), "\(calls)")
        #expect(calls.last == "open shell-01 run=2 npm run dev @ /app", "\(calls)")
        let restarted = try #require(await listedShell(core, "shell-01"))
        #expect(restarted.status == .running)
        #expect(restarted.exitCode == nil)
        await core.shellExited("shell-01", run: 1, code: 1)
        #expect(await listedShell(core, "shell-01")?.status == .running, "the old run's exit is not the new run's")
    }

    @Test func aRunningShellCannotBeRemoved() async throws {
        let core = shellCore()
        _ = try await openNpm(core)
        await #expect(throws: OrchestratorToolError("stop shell-01 before removing it")) {
            try await core.removeShell("shell-01")
        }
        _ = try await core.stopShell("shell-01")
        _ = try await core.removeShell("shell-01")
        #expect(await core.snapshot().shells.isEmpty)
    }
}
