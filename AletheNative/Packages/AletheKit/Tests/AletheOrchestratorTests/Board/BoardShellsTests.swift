@testable import AletheOrchestrator
import Foundation
import Testing

private func shell(_ id: String, owner: String?, cwd: String = "/repo/app",
                   status: ShellStatus = .running) -> Shell {
    Shell(id: id, name: "npm", command: "npm run dev", cwd: cwd, owner: owner.map(ShellOwner.planner), status: status)
}

@Suite struct BoardShellsTests {
    @Test func theActivePlannersShellsHangOffItAndAGonePlannersStandAloneInItsProject() {
        let shells = [
            shell("shell-01", owner: "planner-a"),
            shell("shell-02", owner: "planner-b"),
            shell("shell-03", owner: "planner-gone"),
            shell("shell-04", owner: nil),
            shell("shell-05", owner: "planner-gone", cwd: "/elsewhere"),
        ]
        let board = BoardShells.forBoard(shells, activePlanner: "planner-a",
                                         livePlanners: ["planner-a", "planner-b"], projectFolder: "/repo")
        #expect(board.map(\.id) == ["shell-01", "shell-03", "shell-04"])
        #expect(board.map(\.attachment) == [.attached, .detached, .detached])
    }

    @Test func aProjectWithNoFolderShowsEveryShellWhoseOwnerIsGone() {
        let shells = [shell("shell-01", owner: "gone", cwd: "/a"), shell("shell-02", owner: "live", cwd: "/b")]
        let board = BoardShells.forBoard(shells, activePlanner: nil, livePlanners: ["live"], projectFolder: "")
        #expect(board.map(\.id) == ["shell-01"])
    }

    @Test func aRunningShellCanBeStoppedOrRestartedAndAFinishedOneRunAgainOrRemoved() {
        #expect(BoardShells.controls(for: .running) == [.stop, .restart])
        #expect(BoardShells.controls(for: .exited) == [.play, .remove])
        #expect(BoardShells.controls(for: .stopped) == [.play, .remove])
    }
}
