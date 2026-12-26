import AletheChat
import AletheFoundation
import Foundation

enum ClaudeStreamSupport {
    static func conversation(_ agent: ChatAgent = .claude) -> ChatConversation {
        var conversation = ChatConversation(id: "c1", agent: agent, title: "fix the parser", cwd: "D:\\repo",
                                            model: "opus", permissionMode: .acceptEdits, createdAt: 0)
        conversation.messages = [.user(ChatUserMessage(id: "u1", text: "fix the parser", at: 0))]
        return conversation
    }

    static func object(_ json: String) -> JSONObject {
        (try? JSONDecoder().decode(JSONObject.self, from: Data(json.utf8))) ?? [:]
    }

    static func run(_ events: [String], from start: ChatConversation = conversation(),
                    live: ChatLive = ChatLive(busy: true)) -> ChatStreamState {
        var state = ChatStreamState(conversation: start, live: live)
        for (index, event) in events.enumerated() {
            ClaudeChatStream.apply(object(event), to: &state, at: Double(1_000 + index * 1_000))
        }
        return state
    }

    static func lastReply(_ conversation: ChatConversation) -> ChatAssistantMessage? {
        guard case .assistant(let reply) = conversation.messages.last else { return nil }
        return reply
    }

    static func tool(_ block: ChatBlock?) -> ChatToolBlock? {
        guard case .tool(let tool) = block else { return nil }
        return tool
    }

    static func delta(_ delta: String) -> String {
        #"{"type":"stream_event","event":{"type":"content_block_delta","delta":\#(delta)}}"#
    }

    static func start(_ block: String) -> String {
        #"{"type":"stream_event","event":{"type":"content_block_start","content_block":\#(block)}}"#
    }

    static func toolUse(_ id: String, _ name: String, _ input: String, parent: String? = nil) -> String {
        let parentJSON = parent.map { "\"\($0)\"" } ?? "null"
        return #"{"type":"assistant","parent_tool_use_id":\#(parentJSON),"#
            + #""message":{"content":[{"type":"tool_use","id":"\#(id)","name":"\#(name)","input":\#(input)}]}}"#
    }

    static func toolResult(_ id: String, _ content: String, parent: String? = nil, extra: String = "null") -> String {
        let parentJSON = parent.map { "\"\($0)\"" } ?? "null"
        return #"{"type":"user","parent_tool_use_id":\#(parentJSON),"tool_use_result":\#(extra),"#
            + #""message":{"content":[{"type":"tool_result","tool_use_id":"\#(id)","content":"\#(content)"}]}}"#
    }
}
