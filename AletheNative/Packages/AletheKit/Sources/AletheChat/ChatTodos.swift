import AletheFoundation

public struct ChatTodo: Hashable, Sendable {
    public var id: String?
    public var text: String
    public var status: ChatPlanStepStatus

    public init(id: String? = nil, text: String, status: ChatPlanStepStatus) {
        self.id = id
        self.text = text
        self.status = status
    }
}

public enum ChatTodos {
    private static let statuses: [String: ChatPlanStepStatus] = [
        "completed": .completed, "in_progress": .inProgress, "inProgress": .inProgress,
    ]

    public static func current(_ conversation: ChatConversation) -> [ChatTodo] {
        var todos: [ChatTodo] = []
        for message in conversation.messages {
            guard case .assistant(let reply) = message else { continue }
            for block in reply.blocks {
                if case .plan(let plan) = block {
                    todos = plan.steps.map { ChatTodo(text: $0.text, status: $0.status) }
                } else if case .tool(let tool) = block {
                    todos = apply(tool, to: todos)
                }
            }
        }
        return todos
    }

    private static func status(_ value: JSONValue?) -> ChatPlanStepStatus {
        value?.stringValue.flatMap { statuses[$0] } ?? .pending
    }

    private static func apply(_ tool: ChatToolBlock, to todos: [ChatTodo]) -> [ChatTodo] {
        if tool.name == "TodoWrite", let items = tool.input["todos"]?.arrayValue {
            return items.compactMap { raw in
                let todo = raw.objectValue
                let state = status(todo?["status"])
                let active = state == .inProgress ? todo?["activeForm"]?.stringValue : nil
                let text = (active ?? todo?["content"]?.stringValue)?.nonEmpty
                return text.map { ChatTodo(text: $0, status: state) }
            }
        }
        guard tool.isError != true else { return todos }
        if tool.name == "TaskCreate", let subject = tool.input["subject"]?.nonEmptyString {
            let id = (tool.result ?? "").firstMatch(of: /#(\w+)/).map { String($0.1) }
            return todos + [ChatTodo(id: id, text: subject, status: .pending)]
        }
        guard tool.name == "TaskUpdate", let id = taskID(tool.input), !id.isEmpty else { return todos }
        if tool.input["status"]?.stringValue == "deleted" { return todos.filter { $0.id != id } }
        return todos.map { todo in
            guard todo.id == id else { return todo }
            var updated = todo
            updated.text = tool.input["subject"]?.stringValue ?? todo.text
            if tool.input["status"] != nil { updated.status = status(tool.input["status"]) }
            return updated
        }
    }

    private static func taskID(_ input: JSONObject) -> String? {
        if let id = input["taskId"]?.stringValue ?? input["id"]?.stringValue { return id }
        return input["taskId"]?.finiteNumber.map(ChatNumber.text)
    }
}
