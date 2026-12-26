import AletheFoundation
import Foundation

public enum ChatOfferAnswer: Hashable, Sendable {
    case waiting
    case kept
    case opened(String)
}

public struct ChatOffer: Hashable, Sendable {
    static let defaultModels: [ChatAgent: String] = [.claude: "opus", .codex: ""]

    public var toolID: String
    public var title: String
    public var brief: String
    public var reason: String
    public var role: String
    public var agent: ChatAgent

    public init?(tool: ChatToolBlock, in conversation: ChatConversation) {
        guard ChatOrchestration.action(tool.name) == ChatOrchestration.offerChat, tool.endedAt != nil,
              tool.isError != true else {
            return nil
        }
        let text = { (key: String) in
            tool.input[key]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
        guard ChatOffer.sendsAsPrompt(text("brief")) else { return nil }
        toolID = tool.id
        title = text("title")
        brief = text("brief")
        reason = text("reason")
        role = text("role")
        let requested = ChatAgent(rawValue: text("agent"))
        agent = requested == .claude || requested == .codex ? requested : conversation.agent
    }

    public static func sendsAsPrompt(_ brief: String) -> Bool {
        !brief.isEmpty && !ChatShell.inShellMode(brief) && !brief.hasPrefix("/")
    }

    public var briefTokens: Int {
        max(1, Int((Double(brief.count) / 4).rounded()))
    }

    public static func answer(_ toolID: String, in conversation: ChatConversation) -> ChatOfferAnswer {
        guard let answer = conversation.offers?[toolID] else { return .waiting }
        return answer.map(ChatOfferAnswer.opened) ?? .kept
    }

    public func conversation(from source: ChatConversation, id: String, at now: Double) -> ChatConversation {
        let same = agent == source.agent
        let name = title.isEmpty ? ChatFormat.titleFromPrompt(brief) : title
        var made = ChatConversation(id: id, agent: agent, title: name, cwd: source.cwd,
                                    model: same ? source.model : Self.defaultModels[agent] ?? "",
                                    permissionMode: source.permissionMode, createdAt: now)
        made.projectId = source.projectId
        made.effort = same ? source.effort : nil
        var handoff = ChatHandoff(fromId: source.id, fromAgent: source.agent, fromTitle: source.title, context: "")
        handoff.delivered = true
        made.handoff = handoff
        return made
    }
}
