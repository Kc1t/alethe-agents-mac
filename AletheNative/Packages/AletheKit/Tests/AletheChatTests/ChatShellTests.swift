@testable import AletheChat
import Foundation
import Testing

@Suite("Chat shell runs")
struct ChatShellTests {
    private static func run(_ id: String, _ text: String, output: String = "out", code: Int = 0) -> ChatMessage {
        var message = ChatUserMessage(id: id, text: text, at: 1)
        var shell = ChatShellRun(status: code == 0 ? .done : .failed)
        shell.exitCode = code
        shell.output = output
        message.shell = shell
        return .user(message)
    }

    private static func prompt(_ id: String, _ text: String) -> ChatMessage {
        .user(ChatUserMessage(id: id, text: text, at: 1))
    }

    private static func user(_ message: ChatMessage) -> ChatUserMessage? {
        guard case .user(let user) = message else { return nil }
        return user
    }

    @Test func aLineThatStartsWithABangAndHasACommandIsShellInput() {
        #expect(ChatShell.isShellInput("!git status"))
        #expect(ChatShell.isShellInput("  ! ls -la "))
        #expect(!ChatShell.isShellInput("!"))
        #expect(!ChatShell.isShellInput("! "))
        #expect(!ChatShell.isShellInput("why does !important fail?"))
        #expect(ChatShell.inShellMode(" !npm"))
        #expect(!ChatShell.inShellMode("npm !"))
        #expect(ChatShell.command(of: "  !  npm test -- --run ") == "npm test -- --run")
    }

    @Test func aResultReadsAsHowTheRunEnded() {
        let result = ChatShellResult(exitCode: 0, output: "ok", durationMs: 12)
        let done = ChatShell.run(of: result)
        #expect(done.status == .done && done.exitCode == 0 && done.output == "ok" && done.durationMs == 12)
        #expect(done.truncated == nil)
        #expect(ChatShell.run(of: ChatShellResult(exitCode: 2, output: "")).status == .failed)
        #expect(ChatShell.run(of: ChatShellResult(exitCode: 2, output: "")).output == nil)
        #expect(ChatShell.run(of: ChatShellResult(exitCode: nil, output: "", timedOut: true)).status == .timedOut)
        #expect(ChatShell.run(of: ChatShellResult(exitCode: nil, output: "", cancelled: true)).status == .cancelled)
        #expect(ChatShell.run(of: ChatShellResult(exitCode: 0, output: "a", truncated: true)).truncated == true)
        #expect(ChatShell.settledStatus(ChatShellRun(status: .running), running: true) == .running)
        #expect(ChatShell.settledStatus(ChatShellRun(status: .running), running: false) == .cancelled)
    }

    @Test func theRunsSinceTheLastAgentTurnGoBeforeTheNextPrompt() throws {
        let messages = [
            Self.prompt("u1", "hello"), Self.run("s1", "!git status"),
            Self.run("s2", "!npm test", output: "FAIL", code: 1), Self.prompt("u2", "fix the test"),
        ]
        #expect(ChatShell.runsBefore(messages, beforeId: "u2").map(\.id) == ["s1", "s2"])
        #expect(ChatShell.runsBefore(messages, beforeId: nil).isEmpty)
        #expect(ChatShell.runsBefore(Array(messages.prefix(3)), beforeId: nil).map(\.id) == ["s1", "s2"])
        #expect(ChatShell.withContext("hi", runs: []) == "hi")
        let failed = try #require(Self.user(Self.run("s1", "!npm test", output: "FAIL a.test.ts", code: 1)))
        let expected = "Before this message I ran these commands in this folder:\n\n"
            + "```\n$ npm test\nFAIL a.test.ts\n```\n(exit code 1)\n\n---\n\nfix it"
        #expect(ChatShell.withContext("fix it", runs: [failed]) == expected)
    }

    @Test func onlyTheLastRunsAndTheEndOfALongOutputAreCarried() {
        let runs = (0..<7).compactMap { index in
            Self.user(Self.run("s\(index)", "!echo \(index)",
                               output: index == 6 ? String(repeating: "x", count: 9_000) + "END" : "ok"))
        }
        let text = ChatShell.withContext("go", runs: runs)
        #expect(text.contains("I ran 7 commands in this folder; the last 5:"))
        #expect(!text.contains("$ echo 1\n"))
        #expect(text.contains("$ echo 2"))
        #expect(text.contains("END"))
        #expect(text.contains("earlier output cut"))
        #expect(text.count < 10_000)
    }

    @Test func aRunReadsAsACommandAndItsOutputInAFence() throws {
        let fenced = try #require(Self.user(Self.run("s1", "!cat README.md", output: "see ```js\ncode\n```")))
        #expect(ChatShell.runText(fenced).hasPrefix("````\n$ cat README.md"))
        var stopped = ChatUserMessage(id: "s2", text: "!sleep 9", at: 1)
        stopped.shell = ChatShellRun(status: .cancelled)
        #expect(ChatShell.runText(stopped) == "```\n$ sleep 9\n```\n(stopped by the user)")
        var missing = ChatShellRun(status: .failed)
        missing.error = "directory_not_found"
        stopped.shell = missing
        #expect(ChatShell.runText(stopped).contains("(could not run: directory_not_found)"))
        let printed = try #require(Self.user(Self.run("s3", "!pwd", output: "/repo")))
        #expect(ChatShell.userMessageText(printed) == "```\n$ pwd\n/repo\n```\n(exit code 0)")
        #expect(ChatShell.userMessageText(ChatUserMessage(id: "u", text: "hi", at: 1)) == "hi")
    }

    @Test func theOutputLosesColorsTitlesAndProgressRedraws() {
        let raw = "\u{1b}]0;title\u{7}\u{1b}[32mok\u{1b}[0m\r\n10%\r50%\r100%\nend  \n\n"
        #expect(ChatShellText.clean(raw) == "ok\n100%\nend")
        #expect(ChatShellText.clean("a\tb\u{7}\ncafé ✓") == "a\tb\ncafé ✓")
    }

    @Test func aLongOutputKeepsItsLastBytesFromAWholeLine() {
        var capture = ChatShellCapture(limit: 16)
        for index in 0..<10 { capture.push(ArraySlice(Array("line \(index)\n".utf8))) }
        #expect(capture.finish() == ChatShellText(text: "line 8\nline 9", truncated: true))
        var short = ChatShellCapture()
        short.push(ArraySlice(Array("hello\n".utf8)))
        short.push(ArraySlice(Array("world\n".utf8)))
        #expect(short.finish() == ChatShellText(text: "hello\nworld", truncated: false))
    }

    @Test func anExportAndAHandoffShowWhatACommandPrinted() {
        var prompt = ChatUserMessage(id: "s", text: "!pwd", at: 1)
        var shell = ChatShellRun(status: .done)
        shell.exitCode = 0
        shell.output = "/repo"
        prompt.shell = shell
        let conversation = ChatConversation(id: "c", agent: .claude, title: "t", cwd: "/repo", model: "", createdAt: 0,
                                            messages: [.user(prompt)])
        let ran = "```\n$ pwd\n/repo\n```\n(exit code 0)"
        #expect(ChatShell.userMessageText(prompt) == ran)
        #expect(ChatFormat.conversationMarkdown(conversation, user: "You", agent: "Claude").contains(ran))
        #expect(ChatFormat.handoffContext(conversation, agent: "Claude Code").contains("User: " + ran))
    }
}
