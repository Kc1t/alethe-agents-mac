import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

@Suite struct ActivityTextTests {
    @Test func commandOutputLosesTerminalEscapesAndCarriageReturns() {
        #expect(ActivityText.cleanOutput("\u{1B}[32mok\u{1B}[0m\r\nnext") == "ok\nnext")
        #expect(ActivityText.cleanOutput("\u{1B}]0;title\u{07}done") == "done")
        #expect(ActivityText.cleanOutput("50%\r100%") == "50%\n100%")
        #expect(ActivityText.cleanOutput("line\r") == "line\r")
        #expect(ActivityText.cleanOutput("half\u{1B}[3") == "half\u{1B}[3")
        #expect(ActivityText.cleanOutput(ActivityText.cleanOutput("half\u{1B}[3") + "2mgreen") == "halfgreen")
        #expect(ActivityText.cleanOutput("a\u{1B}\u{E9}bc") == "a\u{E9}bc")
    }

    @Test func aWrappedShellCommandIsShownAsTheScriptItRuns() {
        let pwsh = #""C:\\Program Files\\PowerShell\\7\\pwsh.exe" -Command 'cargo test'"#
        #expect(ActivityText.displayCommand(pwsh, actions: nil) == "cargo test")
        let powershell = #"powershell.exe -NoProfile -Command "Set-Content -Path a.txt -Value 'x'""#
        #expect(ActivityText.displayCommand(powershell, actions: nil) == "Set-Content -Path a.txt -Value 'x'")
        #expect(ActivityText.displayCommand(#"/bin/bash -lc "echo \"hi\" && ls""#, actions: nil) == #"echo "hi" && ls"#)
        #expect(ActivityText.displayCommand("cmd.exe /c dir /b", actions: nil) == "dir /b")
        #expect(ActivityText.displayCommand("cargo build", actions: nil) == "cargo build")
        let actions: OrderedJSON = [["type": "unknown", "command": "run --flag"]]
        #expect(ActivityText.displayCommand(#"C:\tools\run.exe --flag"#, actions: actions) == "run --flag")
        #expect(ActivityText.displayCommand(#"bash -lc 'it'"'"'s'"#, actions: nil) == #"'it'"'"'s'"#)
    }

    @Test func pathsInsideTheWorkerFolderAreShownRelativeToIt() {
        let cwd = ActivityFixture.cwd
        #expect(ActivityText.relativePath(#"D:\work\app\src\a.ts"#, cwd: cwd) == #"src\a.ts"#)
        #expect(ActivityText.relativePath("d:/WORK/app/src/a.ts", cwd: cwd) == "src/a.ts")
        #expect(ActivityText.relativePath(#"D:\work\application\a.ts"#, cwd: cwd) == #"D:\work\application\a.ts"#)
        #expect(ActivityText.relativePath("/home/me/app/lib.rs", cwd: "/home/me/app/") == "lib.rs")
        #expect(ActivityText.relativePath("README.md", cwd: cwd) == "README.md")
    }

    @Test func exitCodesAndClippingReadLikeWindows() {
        #expect(ActivityText.exitCode(of: "  Exit code 2\nls: x") == 2)
        #expect(ActivityText.exitCode(of: "Exit code -1") == -1)
        #expect(ActivityText.exitCode(of: "exit 2") == nil)
        #expect(ActivityText.clip("abcdef", 3) == "abc…")
        #expect(ActivityText.clip("abc", 3) == "abc")
    }
}
