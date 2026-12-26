import AletheFoundation

public struct ChatCatalogCommand: Hashable, Sendable {
    public var name: String
    public var description: String
    public var argumentHint: String?

    public init(name: String, description: String, argumentHint: String? = nil) {
        self.name = name
        self.description = description
        self.argumentHint = argumentHint
    }
}

public struct ChatCatalogAgent: Hashable, Sendable {
    public var name: String
    public var description: String?
}

public struct ChatCatalogModel: Hashable, Sendable {
    public var value: String
    public var resolvedModel: String?
    public var displayName: String
    public var description: String?
    public var supportedEffortLevels: [String]?

    public init(value: String, displayName: String) {
        self.value = value
        self.displayName = displayName
    }
}

public struct ChatMcpServer: Hashable, Sendable, Identifiable {
    public static let connected = "connected"
    public static let failed = "failed"
    public static let needsAuth = "needs-auth"
    public static let pending = "pending"
    public static let disabled = "disabled"

    public var name: String
    public var status: String
    public var error: String?
    public var source: String?
    public var scope: String?
    public var transport: String?

    public var id: String { name }

    public init(name: String, status: String) {
        self.name = name
        self.status = status
    }
}

public struct ChatClaudeCatalog: Hashable, Sendable {
    public var commands: [ChatCatalogCommand] = []
    public var agents: [ChatCatalogAgent] = []
    public var models: [ChatCatalogModel] = []
    public var mcpServers: [ChatMcpServer] = []

    public init() {}

    public init(initialize response: JSONObject, mcp: [ChatMcpServer]) {
        commands = response["commands"].objects.compactMap(Self.command)
        agents = response["agents"].objects.compactMap(Self.agent)
        models = response["models"].objects.compactMap(Self.model)
        mcpServers = mcp
    }

    private static func command(_ entry: JSONObject) -> ChatCatalogCommand? {
        guard let name = entry["name"]?.nonEmptyString else { return nil }
        return ChatCatalogCommand(name: name, description: entry["description"]?.stringValue ?? "",
                                  argumentHint: entry["argumentHint"]?.nonEmptyString)
    }

    private static func agent(_ entry: JSONObject) -> ChatCatalogAgent? {
        guard let name = entry["name"]?.nonEmptyString else { return nil }
        return ChatCatalogAgent(name: name, description: entry["description"]?.nonEmptyString)
    }

    private static func model(_ entry: JSONObject) -> ChatCatalogModel? {
        guard let value = entry["value"]?.nonEmptyString else { return nil }
        var model = ChatCatalogModel(value: value, displayName: entry["displayName"]?.nonEmptyString ?? value)
        model.resolvedModel = entry["resolvedModel"]?.nonEmptyString
        model.description = entry["description"]?.nonEmptyString
        model.supportedEffortLevels = entry["supportedEffortLevels"]?.arrayValue?.compactMap(\.stringValue)
        return model
    }
}

public enum ChatMcp {
    public static func servers(_ response: JSONObject) -> [ChatMcpServer] {
        response["mcpServers"].objects.compactMap { server in
            guard let name = server["name"]?.nonEmptyString else { return nil }
            var entry = ChatMcpServer(name: name, status: server["status"]?.nonEmptyString ?? ChatMcpServer.pending)
            entry.error = server["error"]?.nonEmptyString
            entry.source = server["source"]?.nonEmptyString
            entry.scope = server["scope"]?.nonEmptyString
            entry.transport = server["config"]?.objectValue?["type"]?.nonEmptyString
            return entry
        }
    }

    static let statusRequest: JSONObject = ["subtype": .string("mcp_status")]

    static func reconnect(_ name: String) -> JSONObject {
        ["subtype": .string("mcp_reconnect"), "serverName": .string(name)]
    }

    static func toggle(_ name: String, enabled: Bool) -> JSONObject {
        ["subtype": .string("mcp_toggle"), "serverName": .string(name), "enabled": .bool(enabled)]
    }
}
