import AletheIntegrations
@testable import AletheOrchestrator
import Foundation

enum ActivityFixture {
    static let cwd = #"D:\work\app"#

    static func codex(_ buffer: inout WorkerActivityBuffer, _ message: OrderedJSON, now: UInt64 = 1_000) {
        CodexActivity.record(&buffer, message, cwd: cwd, now: now)
    }

    static func claude(_ buffer: inout WorkerActivityBuffer, _ message: OrderedJSON, now: UInt64 = 1_000) {
        ClaudeActivity.record(&buffer, message, cwd: cwd, now: now)
    }

    static func notify(_ method: String, _ params: OrderedJSON) -> OrderedJSON {
        ["method": .string(method), "params": params]
    }

    static func ids(_ items: [WorkerActivityItem]) -> [String] { items.map(\.id) }

    static func assistant(_ uuid: String, parent: String? = nil, _ block: OrderedJSON) -> OrderedJSON {
        [
            "type": "assistant",
            "message": ["id": "msg_01", "role": "assistant", "content": [block]],
            "parent_tool_use_id": parent.map(OrderedJSON.string) ?? .null,
            "uuid": .string(uuid),
        ]
    }

    static func toolResult(_ id: String, _ content: OrderedJSON, isError: Bool? = nil) -> OrderedJSON {
        var block: OrderedJSONObject = ["type": "tool_result", "tool_use_id": .string(id), "content": content]
        block["is_error"] = isError.map(OrderedJSON.bool)
        return ["type": "user", "message": ["role": "user", "content": [.object(block)]]]
    }

    static func repeated(_ text: String, _ count: Int) -> String { String(repeating: text, count: count) }
}
