import AletheFoundation
import Foundation

enum ChatStreamValues {
    static let storedResultLimit = 4_000
    static let streamedHead = 8_192
    static let streamedInputFields = ["file_path", "command", "pattern", "description", "url", "query"]
    static let permissionModes: Set<String> = ["default", "acceptEdits", "plan", "bypassPermissions"]
    static let taskStatuses: [String: ChatTaskStatus] = [
        "running": .running, "pending": .running, "completed": .completed, "failed": .failed,
        "stopped": .stopped, "killed": .stopped, "cancelled": .stopped,
    ]

    static func toolResultText(_ content: JSONValue?) -> String {
        if let text = content?.stringValue { return text }
        return content.objects.compactMap { part in
            if part["type"]?.stringValue == "text" { return part["text"]?.stringValue }
            return part["type"]?.stringValue == "image" ? "[image]" : nil
        }.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    static func clip(_ text: String) -> String {
        text.count > storedResultLimit ? String(text.prefix(storedResultLimit)) + "\n…" : text
    }

    static func contextUsed(_ usage: JSONObject?) -> Double? {
        guard let usage else { return nil }
        let keys = ["input_tokens", "cache_read_input_tokens", "cache_creation_input_tokens", "output_tokens"]
        return ChatNumber.positive(keys.reduce(0) { $0 + usage[$1].orZero })
    }

    static func totalTokens(_ usage: JSONObject?) -> Double? {
        contextUsed(usage)
    }

    static func contextWindow(_ modelUsage: JSONObject?) -> Double? {
        let windows = (modelUsage ?? [:]).values.map { $0.objectValue?["contextWindow"].orZero ?? 0 }
        return windows.filter { $0 > 0 }.max()
    }

    static func permissionMode(_ value: JSONValue?) -> ChatPermissionMode? {
        guard let name = value?.stringValue, permissionModes.contains(name) else { return nil }
        return ChatPermissionMode(rawValue: name)
    }

    static func taskStatus(_ value: JSONValue?) -> ChatTaskStatus? {
        value?.stringValue.flatMap { taskStatuses[$0] }
    }

    static func streamedInput(_ json: String) -> JSONObject {
        streamedInputFields.reduce(into: [:]) { input, field in
            let pattern = #""\#(field)"\s*:\s*"((?:[^"\\]|\\.)*)""#
            guard let regex = try? Regex(pattern), let match = try? regex.firstMatch(in: json),
                  match.output.count > 1, let captured = match.output[1].substring else { return }
            let raw = String(captured)
            let decoded = try? JSONDecoder().decode(String.self, from: Data("\"\(raw)\"".utf8))
            input[field] = .string(decoded ?? raw)
        }
    }
}
