import Foundation

public struct CommitSuggestEngine: Codable, Equatable, Hashable, Sendable {
    public static let agents = ["claude", "codex"]
    public static let efforts = ["", "low", "medium", "high"]
    public static let claudeAliases = ["haiku", "sonnet", "opus"]
    public static let storageKey = "commitSuggest"
    public static let fallback = CommitSuggestEngine(agent: "claude", model: "haiku", effort: "")

    public var agent: String
    public var model: String
    public var effort: String

    private enum CodingKeys: String, CodingKey {
        case agent, model, effort
    }

    public init(agent: String, model: String, effort: String) {
        self.agent = agent
        self.model = model
        self.effort = effort
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let agent = (try? container.decodeIfPresent(String.self, forKey: .agent)) == "codex" ? "codex" : "claude"
        self.agent = agent
        model = (try? container.decodeIfPresent(String.self, forKey: .model)) ?? Self.defaultModel(for: agent)
        effort = (try? container.decodeIfPresent(String.self, forKey: .effort)) ?? ""
    }

    public static func defaultModel(for agent: String) -> String {
        agent == "codex" ? "" : "haiku"
    }

    public static func read(_ data: Data?) -> CommitSuggestEngine {
        guard let data, let engine = try? JSONDecoder().decode(CommitSuggestEngine.self, from: data) else {
            return fallback
        }
        return engine
    }

    public var encoded: Data {
        (try? JSONEncoder().encode(self)) ?? Data()
    }

    public func switching(to agent: String) -> CommitSuggestEngine {
        guard agent != self.agent else { return self }
        return CommitSuggestEngine(agent: agent, model: Self.defaultModel(for: agent), effort: "")
    }
}

public struct CommitSuggestModel: Hashable, Identifiable, Sendable {
    public var value: String
    public var label: String

    public var id: String { value }

    public init(value: String, label: String) {
        self.value = value
        self.label = label
    }

    public static func label(_ model: String) -> String {
        guard claudeAlias(model) else { return model }
        return model.prefix(1).uppercased() + model.dropFirst()
    }

    public static func claudeOptions() -> [CommitSuggestModel] {
        CommitSuggestEngine.claudeAliases.map { CommitSuggestModel(value: $0, label: label($0)) }
    }

    private static func claudeAlias(_ model: String) -> Bool {
        CommitSuggestEngine.claudeAliases.contains(model)
    }
}
