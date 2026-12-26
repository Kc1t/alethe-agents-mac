import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

@Suite(.timeLimit(.minutes(1))) struct ShellRepeatTests {
    @Test func aSecondOpenWithTheSameCommandAndCwdAdoptsTheRunningShell() async throws {
        let host = FakeShellHost()
        let core = shellCore(host)
        let first = try await openNpm(core, planner: "planner-a")
        #expect(first["shellId"] == "shell-01", "\(first)")
        #expect(first["reused"] == nil, "\(first)")

        let second = try await openNpm(core, planner: "planner-b")
        #expect(second["shellId"] == "shell-01", "a second call must adopt the same shell: \(second)")
        #expect(second["reused"] == true, "\(second)")
        #expect(await host.calls.filter { $0.hasPrefix("open ") }.count == 1, "a second process must not start")
        let shells = await core.snapshot().shells
        #expect(shells.count == 1, "only one shell remains")
        #expect(shells.first?.owner == ShellOwner.planner("planner-b"), "the new planner adopts the shell")
    }

    @Test func aStoppedShellIsNotReusedAndAFreshOneOpensInstead() async throws {
        let host = FakeShellHost()
        let core = shellCore(host)
        _ = try await openNpm(core)
        _ = try await core.stopShell("shell-01")

        let reopened = try await openNpm(core)
        #expect(reopened["shellId"] == "shell-02", "a stopped shell is not reused: \(reopened)")
        #expect(reopened["reused"] == nil, "\(reopened)")
        #expect(await host.calls.filter { $0.hasPrefix("open ") }.count == 2)
    }

    @Test func anotherCommandOrFolderOpensAnotherShell() async throws {
        let core = shellCore()
        _ = try await openNpm(core)
        let build = try await callShellTool(core, "alethe_open_shell", ["command": "npm run build", "cwd": "/app"])
        let elsewhere = try await callShellTool(core, "alethe_open_shell", ["command": "npm run dev", "cwd": "/other"])
        #expect(build["shellId"] == "shell-02", "\(build)")
        #expect(elsewhere["shellId"] == "shell-03", "\(elsewhere)")
    }

    @Test func theStatusListsOnlyTheCallersShellsUnlessAll() async throws {
        let core = shellCore()
        _ = try await openNpm(core, planner: "me")
        _ = try await callShellTool(core, "alethe_open_shell", ["command": "cargo watch", "cwd": "/app"],
                                    planner: "other-1")
        let mine = try await callShellTool(core, "alethe_status", [:], planner: "me")
        let listed = mine["shells"]?.arrayValue?.compactMap { $0.objectValue?["id"]?.stringValue }
        #expect(listed == ["shell-01"], "\(mine)")
        #expect(mine["omittedShells"] == 1, "\(mine)")

        let all = try await callShellTool(core, "alethe_status", ["all": true], planner: "me")
        let every = all["shells"]?.arrayValue?.compactMap { $0.objectValue?["id"]?.stringValue }
        #expect(every == ["shell-01", "shell-02"], "the caller's shells come first: \(all)")
        #expect(all["omittedShells"] == 0, "\(all)")
    }

    @Test func theStatusWithAllKeepsTheCallersAndTheRunningShellsFirst() {
        let shells = (1...25).map { number in
            let status: ShellStatus = number.isMultiple(of: 2) ? .running : .stopped
            return Shell(id: OrchestratorID.shell(UInt64(number)), name: "s", command: "c\(number)", cwd: "/app",
                         owner: ShellOwner.planner(number == 3 ? "me" : "other"), status: status)
        }
        let shown = PlannerStatus.shown(shells, caller: "me", all: true).map(\.id)
        #expect(shown.count == 20)
        #expect(shown.first == "shell-03", "the caller's own shell comes first")
        #expect(shown.dropFirst().first == "shell-24", "then the newest running one")
        #expect(PlannerStatus.shown(shells, caller: "me", all: false).map(\.id) == ["shell-03"])
    }
}
