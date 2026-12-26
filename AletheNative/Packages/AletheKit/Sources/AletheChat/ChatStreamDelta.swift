import AletheFoundation

enum ChatStreamDelta {
    static func isDelta(_ event: JSONObject, agent: ChatAgent) -> Bool {
        guard agent == .codex else { return event["type"]?.stringValue == "stream_event" }
        guard event["id"] == nil, let method = event["method"]?.stringValue else { return false }
        return method.hasSuffix("/delta") || method.hasSuffix("Delta")
    }
}
