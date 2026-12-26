import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite struct ChatParityTests {
    private typealias Support = ClaudeStreamSupport

    @Test func keepsContextAroundAChangeAndNumbersBothSides() {
        let hunks = ChatDiffSources.lineDiff(before: "a\nb\nc\nd\ne\nf\ng\nh\n", after: "a\nb\nc\nd\nE\nf\ng\nh\n")
        let lines = [" b", " c", " d", "-e", "+E", " f", " g", " h"]
        #expect(hunks == [ChatDiffHunk(oldStart: 2, newStart: 2, lines: lines)])
    }

    @Test func treatsANewFileAsAllAdditions() {
        #expect(ChatDiffSources.lineDiff(before: "", after: "one\ntwo")
                == [ChatDiffHunk(oldStart: 1, newStart: 1, lines: ["+one", "+two"])])
    }

    @Test func splitsFarApartChangesIntoSeparateHunks() {
        let before = (0..<20).map { "l\($0)" }.joined(separator: "\n")
        let after = before.replacingOccurrences(of: "l1\n", with: "X\n").replacingOccurrences(of: "l18", with: "Y")
        #expect(ChatDiffSources.lineDiff(before: before, after: after).count == 2)
    }

    @Test func readsUnifiedDiffsFromCodexFileChanges() {
        let diff = "--- a/x.ts\n+++ b/x.ts\n@@ -3,2 +3,2 @@\n keep\n-old\n+new\n"
        let parsed = ChatDiffSources.parseUnifiedDiff(diff)
        #expect(parsed == [ChatDiffHunk(oldStart: 3, newStart: 3, lines: [" keep", "-old", "+new"])])
        let change = Support.object(#"{"path":"n.ts","kind":{"type":"add"},"diff":"hi\n"}"#)
        let added = ChatDiffSources.codexChangeDiff(change)
        #expect(added == ChatFileDiff(path: "n.ts", hunks: [ChatDiffHunk(oldStart: 1, newStart: 1, lines: ["+hi"])]))
    }

    @Test func previewsAnEditFromItsInput() {
        let input = Support.object(#"{"file_path":"a.ts","old_string":"x","new_string":"y"}"#)
        #expect(ChatDiffSources.inputDiffs(tool: "Edit", input: input)?.first?.hunks.first?.lines == ["-x", "+y"])
    }

    @Test func usesTheStructuredPatchClaudeReturnsAfterAnEdit() {
        let patch = #"{"filePath":"D:\\repo\\a.txt","structuredPatch":[{"oldStart":1,"newStart":1,"#
            + #""lines":["-hi","\\ No newline at end of file","+hello"]}]}"#
        let state = Support.run([
            Support.toolUse("t1", "Edit", #"{"file_path":"D:\\repo\\a.txt","old_string":"hi","new_string":"hello"}"#),
            Support.toolResult("t1", "updated", extra: patch),
        ])
        let tool = Support.tool(Support.lastReply(state.conversation)?.blocks.first)
        let hunk = ChatDiffHunk(oldStart: 1, newStart: 1, lines: ["-hi", "+hello"])
        #expect(tool?.diffs == [ChatFileDiff(path: "D:\\repo\\a.txt", hunks: [hunk])])
    }

    @Test func nestsSubagentWorkUnderItsAgentStepEvenAfterTheTurnEnded() {
        let state = Support.run([
            Support.toolUse("agent-1", "Agent", #"{"description":"count files"}"#),
            Support.toolResult("agent-1", "Async agent launched"),
            #"{"type":"system","subtype":"task_started","tool_use_id":"agent-1"}"#,
            #"{"type":"result","subtype":"success"}"#,
            Support.toolUse("b1", "Bash", #"{"command":"ls"}"#, parent: "agent-1"),
            #"{"type":"system","subtype":"task_progress","tool_use_id":"agent-1","description":"Running ls"}"#,
            Support.toolResult("b1", "12", parent: "agent-1"),
            #"{"type":"system","subtype":"task_notification","tool_use_id":"agent-1","status":"completed"}"#,
        ])
        let reply = Support.lastReply(state.conversation)
        #expect(reply?.blocks.count == 1)
        let agent = Support.tool(reply?.blocks.first)
        #expect(agent?.task == ChatToolTask(status: .completed))
        let child = Support.tool(agent?.children?.first)
        #expect(agent?.children?.count == 1)
        #expect(child?.name == "Bash" && child?.input["command"] == .string("ls") && child?.result == "12")
    }

    @Test func reopensTheTurnWhenTheCLIContinuesOnItsOwn() {
        let state = Support.run([#"{"type":"system","subtype":"status","status":"requesting"}"#], live: .idle)
        #expect(state.live.busy)
    }

    @Test func showsAToolAsSoonAsItStartsAndFillsItsTargetWhileStreaming() {
        let state = Support.run([
            Support.start(#"{"type":"tool_use","id":"t1","name":"Write"}"#),
            Support.delta(#"{"type":"input_json_delta","partial_json":"{\"file_path\":\"D:\\\\repo\\\\n.ts\",\"con"}"#),
        ])
        let tool = Support.tool(Support.lastReply(state.conversation)?.blocks.first)
        #expect(tool?.name == "Write" && tool?.input["file_path"] == .string("D:\\repo\\n.ts"))
        let done = Support.run([Support.toolUse("t1", "Write", #"{"file_path":"D:\\repo\\n.ts","content":"x"}"#)],
                               from: state.conversation)
        #expect(Support.lastReply(done.conversation)?.blocks.count == 1)
    }

    @Test func streamsThinkingTextAndKeepsItOnTheBlock() {
        let state = Support.run([
            Support.start(#"{"type":"thinking"}"#),
            Support.delta(#"{"type":"thinking_delta","thinking":"hmm"}"#),
            #"{"type":"assistant","message":{"content":[{"type":"thinking","thinking":""}]}}"#,
        ])
        guard case .thinking(let thinking) = Support.lastReply(state.conversation)?.blocks.first else {
            Issue.record("expected a thinking block")
            return
        }
        #expect(thinking.text == "hmm")
    }

    @Test func tracksRetriesCompactionCostAndPermissionModeChanges() {
        let retrying = Support.run([#"{"type":"system","subtype":"api_retry","attempt":2,"max_retries":10}"#])
        #expect(retrying.live.retry == ChatRetry(attempt: 2, max: 10))
        var start = Support.conversation()
        start.permissionMode = .standard
        let state = Support.run([
            #"{"type":"system","subtype":"status","permissionMode":"acceptEdits"}"#,
            #"{"type":"system","subtype":"compact_boundary","compact_metadata":{"pre_tokens":150000}}"#,
            #"{"type":"result","subtype":"success","total_cost_usd":0.0646}"#,
        ], from: start)
        #expect(state.conversation.permissionMode == .acceptEdits)
        let reply = Support.lastReply(state.conversation)
        #expect(reply?.costUsd == 0.0646)
        #expect(reply?.blocks == [.notice(ChatNoticeBlock(notice: "compacted", tokens: 150_000))])
    }

    @Test func remembersTheLastMessageIDForRewindingAndDropsItOnTheNextInit() {
        let reply = #"{"type":"assistant","uuid":"m-1","message":{"content":[{"type":"text","text":"ok"}]}}"#
        let state = Support.run([reply])
        #expect(Support.lastReply(state.conversation)?.lastUuid == "m-1")
        var rewound = state.conversation
        rewound.resumeAt = "m-1"
        let initialized = #"{"type":"system","subtype":"init","session_id":"s2"}"#
        let resumed = Support.run([initialized], from: rewound).conversation
        #expect(resumed.resumeAt == nil && resumed.sessionId == "s2")
    }
}
