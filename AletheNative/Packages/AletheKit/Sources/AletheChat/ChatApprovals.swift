import AletheFoundation
import Foundation

public enum ChatApprovals {
    public static let questionTool = "AskUserQuestion"
    static let detailLimit = 4_000

    public static func claudeQuestions(_ input: JSONObject) -> [ChatQuestion]? {
        guard let items = input["questions"]?.arrayValue else { return nil }
        return items.compactMap { raw in
            let item = raw.objectValue ?? [:]
            guard let question = item["question"]?.nonEmptyString else { return nil }
            return ChatQuestion(id: question, header: text(item["header"]), question: question,
                                options: options(item["options"]), multiSelect: item["multiSelect"].isTrue,
                                allowOther: true)
        }
    }

    public static func codexQuestions(_ params: JSONObject) -> [ChatQuestion] {
        params["questions"].items.compactMap { raw in
            let item = raw.objectValue ?? [:]
            guard let id = item["id"]?.nonEmptyString else { return nil }
            let choices = options(item["options"])
            return ChatQuestion(id: id, header: text(item["header"]), question: text(item["question"]),
                                options: choices, multiSelect: false,
                                allowOther: item["isOther"].isTrue || choices.isEmpty)
        }
    }

    public static func detail(_ input: JSONObject, fallback: String) -> String {
        let keys = ["command", "file_path", "path", "url", "pattern", "description"]
        if let named = keys.lazy.compactMap({ input[$0]?.nonEmptyString }).first { return named }
        guard !input.isEmpty else { return fallback }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let rendered = (try? encoder.encode(input)).flatMap { String(data: $0, encoding: .utf8) } ?? fallback
        return String(rendered.prefix(detailLimit))
    }

    public static func skipsApproval(_ mode: ChatPermissionMode?, tool: String) -> Bool {
        guard ChatOrchestration.action(tool) != ChatOrchestration.offerChat else { return true }
        return mode == .bypassPermissions && tool != questionTool
    }

    public static func skipped(by mode: ChatPermissionMode, _ approvals: [ChatApproval]) -> [ChatApproval] {
        approvals.filter { $0.questions == nil && skipsApproval(mode, tool: $0.tool) }
    }

    public static func switchesLive(_ mode: ChatPermissionMode) -> Bool {
        mode != .bypassPermissions
    }

    static func text(_ value: JSONValue?) -> String { value?.stringValue ?? "" }

    private static func options(_ value: JSONValue?) -> [ChatQuestionOption] {
        value.items.map { raw in
            let option = raw.objectValue ?? [:]
            return ChatQuestionOption(label: text(option["label"]), description: text(option["description"]))
        }
    }
}
