import Foundation

public struct ChatConversation: Hashable, Sendable, Identifiable {
    public var id: String
    public var agent: ChatAgent
    public var title: String
    public var cwd: String
    public var projectId: String?
    public var model: String
    public var resolvedModel: String?
    public var effort: String?
    public var context: ChatContextUsage?
    public var permissionMode: ChatPermissionMode
    public var sessionId: String?
    public var createdAt: Double
    public var updatedAt: Double
    public var untitled: Bool?
    public var openedInTerminalAt: Double?
    public var resumeAt: String?
    public var handoff: ChatHandoff?
    public var offers: [String: String?]?
    public var messages: [ChatMessage]

    public init(id: String, agent: ChatAgent, title: String, cwd: String, model: String,
                permissionMode: ChatPermissionMode = .standard, createdAt: Double, messages: [ChatMessage] = []) {
        self.id = id
        self.agent = agent
        self.title = title
        self.cwd = cwd
        self.model = model
        self.permissionMode = permissionMode
        self.createdAt = createdAt
        self.updatedAt = createdAt
        self.messages = messages
    }
}

extension ChatConversation: Codable {
    enum CodingKeys: String, CodingKey {
        case id, agent, title, cwd, projectId, model, resolvedModel, effort, context, permissionMode, sessionId
        case createdAt, updatedAt, untitled, openedInTerminalAt, resumeAt, handoff, offers, messages
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        agent = (try? values.decodeIfPresent(ChatAgent.self, forKey: .agent)) ?? .claude
        title = (try? values.decodeIfPresent(String.self, forKey: .title)) ?? ""
        cwd = (try? values.decodeIfPresent(String.self, forKey: .cwd)) ?? ""
        projectId = try? values.decodeIfPresent(String.self, forKey: .projectId)
        model = (try? values.decodeIfPresent(String.self, forKey: .model)) ?? ""
        resolvedModel = try? values.decodeIfPresent(String.self, forKey: .resolvedModel)
        effort = try? values.decodeIfPresent(String.self, forKey: .effort)
        context = try? values.decodeIfPresent(ChatContextUsage.self, forKey: .context)
        permissionMode = (try? values.decodeIfPresent(ChatPermissionMode.self, forKey: .permissionMode)) ?? .standard
        sessionId = try? values.decodeIfPresent(String.self, forKey: .sessionId)
        createdAt = (try? values.decodeIfPresent(Double.self, forKey: .createdAt)) ?? 0
        updatedAt = (try? values.decodeIfPresent(Double.self, forKey: .updatedAt)) ?? createdAt
        untitled = try? values.decodeIfPresent(Bool.self, forKey: .untitled)
        openedInTerminalAt = try? values.decodeIfPresent(Double.self, forKey: .openedInTerminalAt)
        resumeAt = try? values.decodeIfPresent(String.self, forKey: .resumeAt)
        handoff = try? values.decodeIfPresent(ChatHandoff.self, forKey: .handoff)
        offers = try? values.decodeIfPresent([String: String?].self, forKey: .offers)
        messages = try values.decodeIfPresent([ChatMessage].self, forKey: .messages) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        try encodeFields(to: encoder)
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(messages, forKey: .messages)
    }

    func encodeFields(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(agent, forKey: .agent)
        try values.encode(title, forKey: .title)
        try values.encode(cwd, forKey: .cwd)
        try values.encode(projectId, forKey: .projectId)
        try values.encode(model, forKey: .model)
        try values.encodeIfPresent(resolvedModel, forKey: .resolvedModel)
        try values.encodeIfPresent(effort, forKey: .effort)
        try values.encodeIfPresent(context, forKey: .context)
        try values.encode(permissionMode, forKey: .permissionMode)
        try values.encode(sessionId, forKey: .sessionId)
        try values.encode(createdAt, forKey: .createdAt)
        try values.encode(updatedAt, forKey: .updatedAt)
        try values.encodeIfPresent(untitled, forKey: .untitled)
        try values.encodeIfPresent(openedInTerminalAt, forKey: .openedInTerminalAt)
        try values.encodeIfPresent(resumeAt, forKey: .resumeAt)
        try values.encodeIfPresent(handoff, forKey: .handoff)
        try values.encodeIfPresent(offers, forKey: .offers)
    }
}
