import AletheFoundation
import Foundation

public enum ChatTurns {
    public static func applyProcessExit(_ state: inout ChatStreamState, code: Int32?, at now: Double) {
        guard state.live.busy else {
            state.live = state.live.afterTurn
            return
        }
        let reason = state.live.stderr ?? code.map { "exit code \($0)" } ?? "process ended"
        state.conversation.withOpenAssistant(at: now) { open in
            open.endedAt = now
            open.durationMs = now - open.startedAt
            open.error = reason
        }
        state.live = state.live.afterTurn
    }

    public static func closeOpenTurns(_ conversation: ChatConversation) -> ChatConversation {
        var closed = conversation
        closed.messages = conversation.messages.map { message in
            guard case .assistant(var reply) = message, reply.endedAt == nil else { return message }
            reply.endedAt = reply.startedAt
            reply.interrupted = true
            return .assistant(reply)
        }
        return closed
    }

    public static func fromClaudeTranscript(_ conversation: ChatConversation,
                                            entries: [JSONObject]) -> ChatConversation {
        var state = ChatStreamState(conversation: conversation)
        state.conversation.messages = []
        var last = conversation.updatedAt
        for (index, entry) in entries.enumerated() {
            let at = entry["timestamp"]?.stringValue.flatMap(milliseconds) ?? last
            last = at
            if entry["type"]?.stringValue == "user", let prompt = promptText(entry) {
                state.conversation.closeOpenTurn(at: at)
                state.conversation.messages.append(.user(ChatUserMessage(id: "u-h\(index)", text: prompt, at: at)))
                continue
            }
            ClaudeChatStream.apply(entry, to: &state, at: at)
            let model = entry["message"]?.objectValue?["model"]?.stringValue
            if entry["type"]?.stringValue == "assistant", let model, !model.isEmpty, !model.hasPrefix("<") {
                state.conversation.resolvedModel = model
            }
        }
        state.conversation.closeOpenTurn(at: last)
        var rebuilt = conversation
        rebuilt.messages = state.conversation.messages
        rebuilt.resolvedModel = state.conversation.resolvedModel
        rebuilt.updatedAt = last
        return rebuilt
    }

    static func milliseconds(_ timestamp: String) -> Double? {
        let date = (try? Date(timestamp, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(timestamp, strategy: Date.ISO8601FormatStyle()))
        return date.map { ($0.timeIntervalSince1970 * ChatFiles.millisecondsPerSecond).rounded() }
    }

    private static func promptText(_ entry: JSONObject) -> String? {
        guard !entry["isMeta"].isTrue else { return nil }
        let content = entry["message"]?.objectValue?["content"]
        let parts = content.objects.filter { $0["type"]?.stringValue == "text" }.map { $0["text"]?.stringValue ?? "" }
        let text = content?.stringValue ?? (parts.isEmpty ? nil : parts.joined(separator: "\n"))
        let noise = /^\s*(<command-|<local-command|<system-reminder|Caveat:)/
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              (try? noise.prefixMatch(in: text)) == nil else { return nil }
        return text
    }
}
