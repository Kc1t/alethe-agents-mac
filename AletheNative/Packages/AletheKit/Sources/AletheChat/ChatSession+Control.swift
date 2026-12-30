import AletheFoundation
import Foundation

public struct ChatControlReply: Hashable, Sendable {
    public static let notRunning = ChatControlReply(notRunning: true)

    public var response: JSONObject?
    public var failure: String?
    public var failureCode: String?
    public var notRunning = false
}

extension ChatSession {
    static let controlTimeout: Duration = .seconds(30)

    public func mcpStatus() async -> [ChatMcpServer]? {
        await control(ChatMcp.statusRequest).response.map(ChatMcp.servers)
    }

    public func reconnectMcp(_ name: String) async -> ChatControlReply {
        await control(ChatMcp.reconnect(name))
    }

    public func toggleMcp(_ name: String, enabled: Bool) async -> ChatControlReply {
        await control(ChatMcp.toggle(name, enabled: enabled))
    }

    func control(_ request: JSONObject) async -> ChatControlReply {
        guard state.conversation.agent == .claude, process != nil else { return .notRunning }
        let requestId = nextControlId("control")
        let reply: JSONObject? = await withCheckedContinuation { continuation in
            do {
                try write(ClaudeChatReplies.control(requestId, request))
            } catch {
                continuation.resume(returning: nil)
                return
            }
            controlReplies[requestId] = continuation
            let wait = Self.controlTimeout
            Task { [weak self] in
                try? await Task.sleep(for: wait)
                await self?.settleControl(requestId, nil)
            }
        }
        guard let reply else { return process == nil ? .notRunning : ChatControlReply(failure: "") }
        guard reply["subtype"]?.stringValue == "success" else {
            return ChatControlReply(failure: reply["error"]?.stringValue ?? "",
                                    failureCode: reply["error_code"]?.stringValue)
        }
        return ChatControlReply(response: reply["response"]?.objectValue ?? [:])
    }

    func takeControlReply(_ event: JSONObject) -> Bool {
        let reply = event["response"]?.objectValue ?? [:]
        guard let requestId = reply["request_id"]?.stringValue, controlReplies[requestId] != nil else { return false }
        settleControl(requestId, reply)
        return true
    }

    func settleControls() {
        let waiting = controlReplies
        controlReplies = [:]
        for continuation in waiting.values { continuation.resume(returning: nil) }
    }

    func settleControl(_ requestId: String, _ reply: JSONObject?) {
        controlReplies.removeValue(forKey: requestId)?.resume(returning: reply)
    }
}
