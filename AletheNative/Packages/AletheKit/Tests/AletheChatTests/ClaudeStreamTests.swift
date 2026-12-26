import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite struct ClaudeStreamTests {
    private typealias Support = ClaudeStreamSupport

    @Test func takesTheSessionAndModelFromInit() {
        let state = Support.run([#"{"type":"system","subtype":"init","session_id":"abc-1","model":"claude-opus-5-5"}"#])
        #expect(state.conversation.sessionId == "abc-1")
        #expect(state.conversation.resolvedModel == "claude-opus-5-5")
    }

    @Test func streamsTextIntoTheDraftAndMovesItIntoABlockWhenTheMessageLands() {
        let streaming = Support.run([
            #"{"type":"stream_event","event":{"type":"content_block_start","content_block":{"type":"text"}}}"#,
            Support.delta(#"{"type":"text_delta","text":"Fou"}"#),
            Support.delta(#"{"type":"text_delta","text":"nd it."}"#),
        ])
        #expect(streaming.live.draft == "Found it.")
        let landed = ClaudeChatStream.applying(
            Support.object(#"{"type":"assistant","message":{"content":[{"type":"text","text":"Found it."}]}}"#),
            to: streaming, at: 9_000)
        #expect(landed.live.draft.isEmpty)
        #expect(Support.lastReply(landed.conversation)?.blocks == [.text(ChatTextBlock(text: "Found it."))])
    }

    @Test func pairsAToolResultWithItsCallAndTimesIt() {
        let state = Support.run([
            Support.toolUse("t1", "Read", #"{"file_path":"a.rs"}"#),
            #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t1","#
                + #""content":[{"type":"text","text":"fn main() {}"}]}]}}"#,
        ])
        let tool = Support.tool(Support.lastReply(state.conversation)?.blocks.first)
        #expect(tool?.name == "Read" && tool?.result == "fn main() {}" && tool?.isError == false)
        #expect(tool?.startedAt == 1_000 && tool?.endedAt == 2_000)
    }

    @Test func measuresThinkingFromItsFirstStreamedBlock() {
        let state = Support.run([
            #"{"type":"stream_event","event":{"type":"content_block_start","content_block":{"type":"thinking"}}}"#,
            #"{"type":"assistant","message":{"content":[{"type":"thinking","thinking":"hmm"}]}}"#,
        ])
        let expected = ChatBlock.thinking(ChatThinkingBlock(text: "hmm", durationMs: 1_000))
        #expect(Support.lastReply(state.conversation)?.blocks.first == expected)
    }

    @Test func closesTheTurnOnResultWithDurationAndTokens() {
        let state = Support.run([
            #"{"type":"assistant","message":{"content":[{"type":"text","text":"Done."}]}}"#,
            #"{"type":"result","subtype":"success","session_id":"abc-1","duration_ms":4800,"#
                + #""usage":{"input_tokens":100,"cache_read_input_tokens":2000,"output_tokens":300}}"#,
        ])
        let reply = Support.lastReply(state.conversation)
        #expect(!state.live.busy && state.conversation.sessionId == "abc-1")
        #expect(reply?.endedAt == 2_000 && reply?.durationMs == 4_800 && reply?.tokens == 2_400)
    }

    @Test func marksATurnWeInterruptedWithoutCallingItAnError() {
        var live = ChatLive(busy: true)
        live.interrupting = true
        let state = Support.run([#"{"type":"result","subtype":"error_during_execution","is_error":true}"#], live: live)
        let reply = Support.lastReply(state.conversation)
        #expect(reply?.interrupted == true && reply?.error == nil)
    }

    @Test func reportsAFailureNobodyAskedForAsAnError() {
        let state = Support.run([#"{"type":"result","subtype":"error_during_execution","errors":["tool crashed"]}"#])
        let reply = Support.lastReply(state.conversation)
        #expect(reply?.error == "tool crashed" && reply?.interrupted == nil)
    }

    @Test func failsTheOpenTurnWithTheLastStderrLine() {
        let live = ChatLive(busy: true, stderr: "Invalid API key")
        var state = ChatStreamState(conversation: Support.conversation(), live: live)
        ChatTurns.applyProcessExit(&state, code: 1, at: 5_000)
        #expect(!state.live.busy)
        #expect(Support.lastReply(state.conversation)?.error == "Invalid API key")
    }

    @Test func leavesAnIdleConversationAlone() {
        var state = ChatStreamState(conversation: Support.conversation())
        ChatTurns.applyProcessExit(&state, code: 0, at: 5_000)
        #expect(state.conversation == Support.conversation())
    }

    @Test func endsAReplyTheAppClosedOnSoItDoesNotLoadAsStillStreaming() {
        var conversation = Support.conversation()
        conversation.messages.append(.assistant(ChatAssistantMessage(id: "a1", startedAt: 10)))
        let reply = Support.lastReply(ChatTurns.closeOpenTurns(conversation))
        #expect(reply?.endedAt == 10 && reply?.interrupted == true)
    }

    @Test func countsTheLastClaudeCallAndTakesTheWindowFromTheResult() {
        let state = Support.run([
            #"{"type":"assistant","message":{"model":"claude-opus-5-5","content":[{"type":"text","text":"ok"}],"#
                + #""usage":{"input_tokens":10,"cache_read_input_tokens":17000,"cache_creation_input_tokens":900,"#
                + #""output_tokens":90}}}"#,
            #"{"type":"result","subtype":"success","modelUsage":{"claude-opus-5-5":{"contextWindow":200000}}}"#,
        ])
        #expect(state.conversation.context == ChatContextUsage(used: 18_000, window: 200_000))
    }
}
