import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite struct CodexStreamTests {
    private typealias Support = ClaudeStreamSupport

    private func run(_ events: [String],
                     from start: ChatConversation = Support.conversation(.codex)) -> ChatStreamState {
        var state = ChatStreamState(conversation: start, live: ChatLive(busy: true))
        for (index, event) in events.enumerated() {
            CodexChatStream.apply(Support.object(event), to: &state, at: Double(1_000 + index * 1_000))
        }
        return state
    }

    @Test func streamsAReplyRunsACommandAndClosesTheTurn() {
        let state = run([
            #"{"method":"turn/started","params":{"turn":{"id":"turn-1"}}}"#,
            #"{"method":"item/started","params":{"item":{"type":"agentMessage","id":"m1"}}}"#,
            #"{"method":"item/agentMessage/delta","params":{"itemId":"m1","delta":"Listing"}}"#,
            #"{"method":"item/completed","params":{"item":{"type":"agentMessage","id":"m1","text":"Listing."}}}"#,
            #"{"method":"item/started","params":{"item":{"type":"commandExecution","id":"c1","#
                + #""command":"\"C:\\Program Files\\PowerShell\\7\\pwsh.exe\" -Command dir"}}}"#,
            #"{"method":"item/commandExecution/outputDelta","params":{"itemId":"c1","delta":"a.txt\n"}}"#,
            #"{"method":"item/completed","params":{"item":{"type":"commandExecution","id":"c1","exitCode":0,"#
                + #""aggregatedOutput":"a.txt\n"}}}"#,
            #"{"method":"thread/tokenUsage/updated","params":{"tokenUsage":{"last":{"totalTokens":1700}}}}"#,
            #"{"method":"turn/completed","params":{"turn":{"id":"turn-1","status":"completed","durationMs":5569}}}"#,
        ])
        #expect(!state.live.busy)
        let reply = Support.lastReply(state.conversation)
        #expect(reply?.blocks.first == .text(ChatTextBlock(text: "Listing.")))
        let tool = Support.tool(reply?.blocks.last)
        #expect(reply?.blocks.count == 2)
        #expect(tool?.name == "Bash" && tool?.input["command"] == .string("dir"))
        #expect(tool?.result == "a.txt\n" && tool?.isError == false)
        #expect(reply?.durationMs == 5_569 && reply?.tokens == 1_700)
    }

    @Test func keepsTheTurnIDSoItCanBeInterrupted() {
        #expect(run([#"{"method":"turn/started","params":{"turn":{"id":"turn-9"}}}"#]).live.turnId == "turn-9")
    }

    @Test func marksAFailedCommandAndAnInterruptedTurn() {
        let state = run([
            #"{"method":"item/started","params":{"item":{"type":"commandExecution","id":"c1","command":"npm test"}}}"#,
            #"{"method":"item/completed","params":{"item":{"type":"commandExecution","id":"c1","exitCode":1}}}"#,
            #"{"method":"turn/completed","params":{"turn":{"status":"interrupted"}}}"#,
        ])
        let reply = Support.lastReply(state.conversation)
        #expect(Support.tool(reply?.blocks.first)?.isError == true)
        #expect(reply?.interrupted == true)
    }

    @Test func stripsTheShellWrapperCodexPutsAroundCommands() {
        #expect(CodexChatStream.commandText(.string(#""C:\x\pwsh.exe" -Command "git status""#)) == "git status")
        #expect(CodexChatStream.commandText(.string("bash -lc ls")) == "bash -lc ls")
    }

    @Test func readsTheCodexTokenUsageAndItsContextWindow() {
        let usage = #"{"method":"thread/tokenUsage/updated","#
            + #""params":{"tokenUsage":{"last":{"totalTokens":52000},"modelContextWindow":258000}}}"#
        let start = ChatStreamState(conversation: Support.conversation())
        let state = CodexChatStream.applying(Support.object(usage), to: start, at: 1_000)
        #expect(state.conversation.context == ChatContextUsage(used: 52_000, window: 258_000))
    }

    @Test func tagsThePromptWithItsTurnSoItCanBeRewound() {
        let state = run([#"{"method":"turn/started","params":{"turn":{"id":"turn-7"}}}"#])
        guard case .user(let prompt) = state.conversation.messages.first else {
            Issue.record("expected the prompt")
            return
        }
        #expect(prompt.turnId == "turn-7")
        let turns = [Support.object(#"{"id":"turn-1","items":[{"type":"userMessage","id":"i","#
            + #""content":[{"type":"text","text":"hi"}]}]}"#)].map(JSONValue.object)
        let history = CodexChatHistory.fromTurns(Support.conversation(.codex), turns: turns)
        guard case .user(let rebuilt) = history.messages.first else {
            Issue.record("expected the rebuilt prompt")
            return
        }
        #expect(rebuilt.turnId == "turn-1")
    }

    @Test func keepsFileDiffsAndExitCodes() {
        let change = #"{"path":"a.ts","kind":{"type":"update"},"diff":"@@ -1 +1 @@\n-a\n+b\n"}"#
        let state = run([
            #"{"method":"item/started","params":{"item":{"type":"fileChange","id":"f1","changes":[\#(change)]}}}"#,
            #"{"method":"item/completed","params":{"item":{"type":"fileChange","id":"f1","status":"completed","#
                + #""changes":[\#(change)]}}}"#,
            #"{"method":"item/started","params":{"item":{"type":"commandExecution","id":"c1","command":"npm test"}}}"#,
            #"{"method":"item/completed","params":{"item":{"type":"commandExecution","id":"c1","exitCode":1,"#
                + #""status":"failed"}}}"#,
        ])
        let tools = (Support.lastReply(state.conversation)?.blocks ?? []).compactMap(Support.tool)
        let hunk = ChatDiffHunk(oldStart: 1, newStart: 1, lines: ["-a", "+b"])
        #expect(tools.first { $0.id == "f1" }?.diffs == [ChatFileDiff(path: "a.ts", hunks: [hunk])])
        let command = tools.first { $0.id == "c1" }
        #expect(command?.input["command"] == .string("npm test") && command?.exitCode == 1 && command?.isError == true)
    }

    @Test func showsTheCodexPlan() {
        let state = run([#"{"method":"turn/plan/updated","params":{"plan":[{"step":"Look","status":"completed"},"#
            + #"{"step":"Fix","status":"inProgress"}]}}"#])
        #expect(ChatTodos.current(state.conversation) == [
            ChatTodo(text: "Look", status: .completed), ChatTodo(text: "Fix", status: .inProgress),
        ])
    }

    @Test func rebuildsBubblesFromAResumedThread() {
        let turn = Support.object(#"{"id":"t1","status":"completed","durationMs":4712,"items":["#
            + #"{"type":"userMessage","id":"i1","content":[{"type":"text","text":"Describe this image."},"#
            + #"{"type":"localImage","path":"D:\\docs\\logo.png"}],"startedAtMs":1000,"completedAtMs":1000},"#
            + #"{"type":"commandExecution","id":"i2","command":"ls","aggregatedOutput":"a.txt","exitCode":0,"#
            + #""startedAtMs":2000,"completedAtMs":2500},"#
            + #"{"type":"agentMessage","id":"i3","text":"A logo.","startedAtMs":3000,"completedAtMs":3200}]}"#)
        var start = Support.conversation(.codex)
        start.messages = []
        let result = CodexChatHistory.fromTurns(start, turns: [.object(turn)])
        #expect(result.messages.map(\.role) == ["user", "assistant"])
        guard case .user(let prompt) = result.messages.first else {
            Issue.record("expected the prompt")
            return
        }
        #expect(prompt.text == "Describe this image." && prompt.attachments?.first?.name == "logo.png")
        let reply = Support.lastReply(result)
        #expect(reply?.durationMs == 4_712 && reply?.blocks.map(\.kind) == ["tool", "text"])
        #expect(result.updatedAt == 3_200)
    }
}
