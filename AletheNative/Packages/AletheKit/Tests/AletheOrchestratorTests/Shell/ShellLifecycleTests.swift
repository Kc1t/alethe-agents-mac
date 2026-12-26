import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private func sample() -> Shell {
    Shell(id: "shell-01", name: "npm", command: "npm run dev", cwd: "/app", owner: ShellOwner.planner("p1"),
          startedAtMs: 1, run: 3, lastOutput: "ready")
}

private func storeFolder(_ name: String) throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: "alethe-\(name)-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

@Suite(.timeLimit(.minutes(1))) struct ShellLifecycleTests {
    @Test func shellsComeBackStoppedAfterARestartAndKeepCounting() async throws {
        let folder = try storeFolder("shell-store")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: OrchestratorJobStore.fileName)
        let store = OrchestratorJobStore(url: url)
        let core = shellCore(store: store)
        _ = try await openNpm(core)
        await store.flush()

        let reopened = shellCore(store: OrchestratorJobStore(url: url))
        await reopened.restore()
        #expect(await listedShell(reopened, "shell-01")?.status == .stopped)
        let next = try await callShellTool(reopened, "alethe_open_shell", ["command": "cargo watch", "cwd": "/app"])
        #expect(next["shellId"] == "shell-02", "\(next)")
    }

    @Test func shuttingDownEndsEveryRunningShellAndKeepsWhatItPrinted() async throws {
        let host = FakeShellHost()
        let core = shellCore(host)
        _ = try await openNpm(core)
        _ = try await callShellTool(core, "alethe_open_shell", ["command": "cargo watch", "cwd": "/app"])
        _ = try await core.stopShell("shell-02")
        await host.prints("ready on :3000\n")
        await core.shutdown()

        let ended = try #require(await listedShell(core, "shell-01"))
        #expect(ended.status == .stopped)
        #expect(ended.lastOutput == "ready on :3000")
        #expect(await host.calls.filter { $0 == "stop shell-01" }.count == 1)
        #expect(await host.calls.filter { $0 == "stop shell-02" }.count == 1, "a stopped shell is not stopped again")
        #expect(await host.calls.last == "close", "the host lets go of everything it still holds")
    }

    @Test func aRestoredShellIsStoppedAndKeepsItsOwnerAndWhatItPrinted() throws {
        let restored = try #require(Shell(record: sample().record))
        #expect(restored.status == .stopped)
        #expect(restored.command == "npm run dev")
        #expect(restored.owner == ShellOwner.planner("p1"))
        #expect(restored.lastOutput == "ready")
        #expect(restored.run == 0)
        #expect(sample().record.objectValue?.keys == [
            "id", "name", "command", "cwd", "owner", "status", "exitCode", "startedAtMs", "ptyId", "lastOutput",
        ])
    }

    @Test func aRecordWrittenBeforeOwnersReadsAsAPlannerAndOneWithNoOwnerAsNone() throws {
        let legacy: OrderedJSON = [
            "id": "shell-01", "name": "npm", "command": "npm run dev", "cwd": "/app", "plannerId": "p1",
            "status": "running", "exitCode": .null, "startedAtMs": 0,
        ]
        #expect(Shell(record: legacy)?.owner == ShellOwner.planner("p1"))
        #expect(Shell(record: ["id": "shell-01", "command": "npm run dev"])?.owner == nil)
        #expect(Shell(record: ["id": "shell-01"]) == nil)
    }

    @Test func theStoreFileRoundTripsShellsAndLeavesThemOutWhenThereAreNone() throws {
        let file = OrchestratorJobsFile(shells: [sample()])
        let restored = try #require(OrchestratorJobsFile(json: file.json))
        #expect(restored.shells.map(\.id) == ["shell-01"])
        #expect(restored.shells.first?.owner == ShellOwner.planner("p1"))
        #expect(OrchestratorJobsFile().json.objectValue?.keys == ["version", "jobs", "planners"])
        #expect(OrchestratorRestore(file: restored, outcome: .loaded).shellCounter == 1)
    }
}

@Suite struct ShellTextTests {
    @Test func escapesAreRemovedAndPlainTextIsKept() {
        let raw = "\u{1b}]0;npm\u{7}\u{1b}[32mready\u{1b}[0m in \u{1b}[1;33m120\u{1b}[0mms\u{1b}[2K\u{1b}[?25h"
        #expect(ShellText.stripANSI(raw) == "ready in 120ms")
        #expect(ShellText.stripANSI("listening on :3000") == "listening on :3000")
        #expect(ShellText.stripANSI("title\u{1b}]2;x\u{1b}\\ done") == "title done")
    }

    @Test func theTailKeepsTheEndAndTheFinalStateOfRewrittenLines() {
        #expect(ShellText.tail("one\r\ntwo\r\nbuild 10%\rbuild 100%\r\n\r\n", lines: 2) == "two\nbuild 100%")
        #expect(ShellText.tail("\n\n", lines: 5).isEmpty)
        #expect(ShellText.tail("a\nb", lines: 0).isEmpty)
    }

    @Test func aShellIsNamedAfterItsCommandAndPrefixedAsAPty() {
        #expect(ShellText.defaultName("npm run dev") == "npm")
        #expect(ShellText.defaultName("   ") == "shell")
        #expect(sample().ptyID == "orchestrator-shell-01")
        #expect(OrchestratorID.shell(7) == "shell-07")
    }
}
