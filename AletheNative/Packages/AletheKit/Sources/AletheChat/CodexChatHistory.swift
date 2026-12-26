import AletheFoundation
import Foundation

public enum CodexChatHistory {
    public static func fromTurns(_ conversation: ChatConversation, turns: [JSONValue]) -> ChatConversation {
        var state = ChatStreamState(conversation: conversation)
        state.conversation.messages = []
        var last = conversation.updatedAt
        for (turnIndex, value) in turns.enumerated() {
            guard let turn = value.objectValue else { continue }
            for (itemIndex, item) in turn["items"].items.enumerated() {
                guard let item = item.objectValue else { continue }
                let startedAt = item["startedAtMs"]?.finiteNumber ?? last
                let endedAt = item["completedAtMs"]?.finiteNumber ?? startedAt
                last = Swift.max(last, endedAt)
                guard item["type"]?.stringValue == "userMessage" else {
                    replay(item, into: &state, startedAt: startedAt, endedAt: endedAt)
                    continue
                }
                let id = "u-c\(turnIndex)-\(itemIndex)"
                guard var prompt = userMessage(item, id: id, at: startedAt) else { continue }
                prompt.turnId = turn["id"]?.nonEmptyString
                state.conversation.closeOpenTurn(at: startedAt)
                state.conversation.messages.append(.user(prompt))
            }
            if state.conversation.openAssistant != nil {
                let completed: JSONObject = ["method": .string("turn/completed"), "params": .object(["turn": value])]
                CodexChatStream.apply(completed, to: &state, at: last)
            }
        }
        state.conversation.closeOpenTurn(at: last)
        var rebuilt = conversation
        rebuilt.messages = state.conversation.messages
        rebuilt.updatedAt = last
        return rebuilt
    }

    private static func replay(_ item: JSONObject, into state: inout ChatStreamState,
                               startedAt: Double, endedAt: Double) {
        let params = JSONValue.object(["item": .object(item)])
        CodexChatStream.apply(["method": .string("item/started"), "params": params], to: &state, at: startedAt)
        CodexChatStream.apply(["method": .string("item/completed"), "params": params], to: &state, at: endedAt)
    }

    private static func userMessage(_ item: JSONObject, id: String, at time: Double) -> ChatUserMessage? {
        let parts = item["content"].objects
        let text = parts.filter { $0["type"]?.stringValue == "text" }
            .map { $0["text"]?.stringValue ?? "" }.joined(separator: "\n")
        let attachments = parts.compactMap { part -> ChatAttachment? in
            guard part["type"]?.stringValue == "localImage", let path = part["path"]?.nonEmptyString else { return nil }
            let name = path.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? path
            return ChatAttachment(path: path, name: name, size: 0, image: true)
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty else { return nil }
        return ChatUserMessage(id: id, text: text, at: time, attachments: attachments.isEmpty ? nil : attachments)
    }
}
