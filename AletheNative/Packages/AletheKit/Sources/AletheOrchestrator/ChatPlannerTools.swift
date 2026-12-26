import AletheIntegrations
import Foundation

public enum ChatPlannerTools {
    public static let offerChat = "alethe_offer_chat"
    public static let tools = OrchestratorMCP.toolList("chat-tools")
    static let plannerPrefix = "chat-"
    static let roleLimit = 40
    static let agents: Set<String> = ["claude", "codex"]
    static let offeredNote = "The person sees the offer in this chat and decides. Carry on; do not repeat the brief."

    static let instructions = """

        Side chats
        - When the conversation drifts into a separate topic that needs its own long back-and-forth
          (a frontend detail while planning a backend, a long debugging detour), call alethe_offer_chat
          with a self-contained brief and the role of the agent it needs (frontend, tests...) instead of
          going deep here. The person picks yes or no in the chat.
        - Offer it once per topic, then carry on with what you were doing; never repeat the brief here.

        """

    public static func plannerID(conversation id: String) -> String {
        plannerPrefix + id
    }

    public static func conversation(ofPlanner planner: String) -> String? {
        planner.hasPrefix(plannerPrefix) ? String(planner.dropFirst(plannerPrefix.count)) : nil
    }

    public static func isChatPlanner(_ planner: String?) -> Bool {
        planner?.hasPrefix(plannerPrefix) ?? false
    }

    public static func tools(_ base: OrderedJSON, for planner: String?) -> OrderedJSON {
        guard isChatPlanner(planner) else { return base }
        return .array((base.arrayValue ?? []) + (Self.tools.arrayValue ?? []))
    }

    public static func offer(
        _ arguments: OrderedJSONObject, planner: String?
    ) throws(OrchestratorToolError) -> OrderedJSON {
        guard isChatPlanner(planner) else { throw OrchestratorToolError("only a chat in Alethe can offer a new chat") }
        let title = try required(arguments, "title")
        let brief = try required(arguments, "brief")
        if let role = arguments["role"]?.stringValue, role.unicodeScalars.count > roleLimit {
            throw OrchestratorToolError("role must be one or two words")
        }
        guard !isBlank(title), !isBlank(brief) else { throw OrchestratorToolError("title and brief must not be empty") }
        if let agent = arguments["agent"]?.stringValue, !agents.contains(agent) {
            throw OrchestratorToolError("unknown agent \(agent): use claude or codex")
        }
        return ["offered": true, "note": .string(offeredNote)]
    }

    private static func required(
        _ arguments: OrderedJSONObject, _ key: String
    ) throws(OrchestratorToolError) -> String {
        guard let value = arguments[key]?.stringValue else { throw OrchestratorToolError("\(key) is required") }
        return value
    }

    private static func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
