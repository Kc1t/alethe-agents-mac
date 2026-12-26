import AletheChat
import AletheFoundation
import Foundation
import Testing

@Suite struct ChatTypesTests {
    private let windowsConversation = #"""
    {"id":"c_1","agent":"claude","title":"Fix the build","cwd":"/work/app","projectId":null,"model":"opus",
     "effort":"high","context":{"used":1200,"window":200000},"permissionMode":"acceptEdits","sessionId":"s-1",
     "createdAt":1766700000000,"updatedAt":1766700500000,"offers":{"tool-1":"c_2","tool-2":null},
     "handoff":{"fromId":"c_0","fromAgent":"codex","fromTitle":"Plan","context":"notes","delivered":true},
     "messages":[
      {"role":"user","id":"u1","text":"hi","at":1766700000001,
       "attachments":[{"path":"/data/chat-attachments/1-a.png","name":"a.png","size":12,"image":true}],
       "shell":{"status":"done","exitCode":0,"output":"ok","durationMs":12.5}},
      {"role":"assistant","id":"a1","model":"opus","startedAt":1766700000002,"endedAt":1766700000900,
       "durationMs":898,"tokens":321,"costUsd":0.0125,"lastUuid":"uuid-9","blocks":[
        {"kind":"thinking","text":"look","durationMs":40},
        {"kind":"text","text":"Done."},
        {"kind":"tool","id":"t1","name":"Edit","input":{"file_path":"a.ts","replace_all":false},"result":"ok",
         "isError":false,"exitCode":0,"startedAt":1766700000003,"endedAt":1766700000004,
         "diffs":[{"path":"a.ts","hunks":[{"oldStart":1,"newStart":1,"lines":["-a","+b"]}]}],
         "children":[{"kind":"text","text":"nested"}],"task":{"status":"completed","progress":"2/2"}},
        {"kind":"plan","steps":[{"text":"one","status":"inProgress"}],"explanation":"why"},
        {"kind":"notice","notice":"compacted","tokens":5000},
        {"kind":"video","url":"https://example.invalid/v"}]},
      {"role":"system","id":"x1","note":"from a newer version"}]}
    """#

    private func json(_ data: Data) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: data)
    }

    @Test func readsAConversationInTheWindowsFormat() throws {
        let conversation = try JSONDecoder().decode(ChatConversation.self, from: Data(windowsConversation.utf8))
        #expect(conversation.agent == .claude && conversation.permissionMode == .acceptEdits)
        #expect(conversation.projectId == nil && conversation.sessionId == "s-1")
        #expect(conversation.offers?["tool-2"] == .some(nil) && conversation.offers?["tool-1"] == "c_2")
        #expect(conversation.handoff?.fromAgent == .codex)
        #expect(conversation.messages.map(\.role) == ["user", "assistant", "system"])
        guard case .assistant(let reply) = conversation.messages[1] else {
            Issue.record("expected an assistant message")
            return
        }
        #expect(reply.blocks.map(\.kind) == ["thinking", "text", "tool", "plan", "notice", "video"])
        guard case .tool(let tool) = reply.blocks[2] else {
            Issue.record("expected a tool block")
            return
        }
        #expect(tool.input["replace_all"] == .bool(false))
        #expect(tool.diffs?.first?.hunks.first?.lines == ["-a", "+b"])
        #expect(tool.task?.status == .completed)
        #expect(tool.children?.map(\.kind) == ["text"])
    }

    @Test func writesItBackWithTheSameFields() throws {
        let original = Data(windowsConversation.utf8)
        let conversation = try JSONDecoder().decode(ChatConversation.self, from: original)
        let written = try JSONEncoder().encode(conversation)
        #expect(try json(written) == json(original))
        #expect(try JSONDecoder().decode(ChatConversation.self, from: written) == conversation)
    }

    @Test func aMinimalConversationKeepsItsNullsAndDefaults() throws {
        let conversation = ChatConversation(id: "c", agent: .codex, title: "", cwd: "/a", model: "gpt", createdAt: 5)
        let object = try json(JSONEncoder().encode(conversation)).objectValue
        #expect(object?["projectId"] == .null && object?["sessionId"] == .null)
        #expect(object?["permissionMode"] == .string("default"))
        #expect(object?["messages"] == .array([]))
        let sparse = try JSONDecoder().decode(ChatConversation.self, from: Data(#"{"id":"c","agent":"gemini"}"#.utf8))
        #expect(sparse.agent.rawValue == "gemini" && sparse.messages.isEmpty && sparse.permissionMode == .standard)
    }

    @Test func aMalformedKnownBlockIsKeptAsItCame() throws {
        let data = Data(#"{"kind":"tool","name":"Bash"}"#.utf8)
        let block = try JSONDecoder().decode(ChatBlock.self, from: data)
        #expect(block.kind == "tool")
        #expect(block == .unknown(["kind": .string("tool"), "name": .string("Bash")]))
        #expect(try json(JSONEncoder().encode(block)) == json(data))
    }
}
