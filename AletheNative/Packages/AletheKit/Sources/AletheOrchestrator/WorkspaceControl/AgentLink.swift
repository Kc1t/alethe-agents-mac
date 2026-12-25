import AletheIntegrations

public struct AgentLink: Hashable, Sendable, Identifiable {
    public var planner: String
    public var agent: String
    public var computer: String?
    public var outcome: AgentOutcome?
    public var text: String?

    public init(planner: String, agent: String, computer: String? = nil) {
        self.planner = planner
        self.agent = agent
        self.computer = computer
    }

    public var id: String { planner + "\n" + agent }
    public var linkedComputer: String? { WorkspaceControl.linkedComputer(of: planner) }
}

extension FollowedAgents {
    func link(_ link: AgentLink) {
        guard let index = links.firstIndex(where: { $0.id == link.id }) else {
            links.append(link)
            return
        }
        if links[index] != link { links[index] = link }
    }

    public func unlink(_ removed: [AgentLink]) {
        guard !removed.isEmpty else { return }
        let ids = Set(removed.map(\.id))
        links.removeAll { ids.contains($0.id) }
    }

    func learn(from follow: Follow) {
        guard let index = links.firstIndex(where: { $0.planner == follow.planner && $0.agent == follow.terminal })
        else { return }
        var link = links[index]
        if let news = follow.news {
            link.outcome = news.outcome
            link.text = news.detail.flatMap(Self.text)
        } else if !follow.isWaitingForPerson {
            link.outcome = nil
            link.text = nil
        }
        if links[index] != link { links[index] = link }
    }

    private static func text(_ detail: OrderedJSONObject) -> String? {
        let report = detail["terminal"]?.objectValue?["report"]?.objectValue
        return (report ?? detail["lastMessage"]?.objectValue)?["text"]?.stringValue
    }
}
