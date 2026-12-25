import AletheAgents
import AletheModel
import AletheOrchestrator
import Foundation

struct ConversingAgent: Identifiable {
    let id: String
    var tab: PaneTab?
    var pane: PaneID?
    var place: String
    var link: AgentLink?
    var outcome: AgentOutcome?
    var text: String?

    var isWorking: Bool { link != nil && outcome == nil }
    var hasEnded: Bool { outcome.map { ![.needsPerson, .question, .blocked].contains($0) } ?? false }
}

struct AgentConversation: Identifiable {
    var planner: ConversingAgent
    var agents: [ConversingAgent]

    var id: String { planner.id }
}

extension AppEnvironment {
    var agentConversations: [AgentConversation] {
        let links = orchestrator.followed.links
        let planners = links.enumerated().filter { entry in
            links.firstIndex { $0.planner == entry.element.planner } == entry.offset
        }
        return planners.compactMap { _, first in
            let agents = links.filter { $0.planner == first.planner }.compactMap(conversingAgent)
            guard !agents.isEmpty, let planner = conversingPlanner(of: first) else { return nil }
            return AgentConversation(planner: planner, agents: agents)
        }
    }

    var conversingPanes: [PaneID] {
        let panes = agentConversations.flatMap { [$0.planner.pane] + $0.agents.map(\.pane) }.compactMap(\.self)
        return panes.enumerated().filter { panes.firstIndex(of: $0.element) == $0.offset }.map(\.element)
    }

    func showAgents(focusing pane: PaneID? = nil) {
        let panes = conversingPanes
        guard !panes.isEmpty else { return }
        workspace?.update { $0.showAgents(panes, focusing: pane) }
        showingHome = false
    }

    func forgetEndedAgents() {
        let ended = agentConversations.flatMap(\.agents).filter(\.hasEnded).compactMap(\.link)
        orchestrator.followed.unlink(ended)
    }

    private func conversingPlanner(of link: AgentLink) -> ConversingAgent? {
        guard let computer = link.linkedComputer else { return local(link.planner) }
        let known = remoteControl.computers.computers.first { $0.id == computer }?.name
        return ConversingAgent(id: link.planner, place: known ?? String(localized: "agents.linkedComputer"))
    }

    private func conversingAgent(_ link: AgentLink) -> ConversingAgent? {
        guard link.computer == nil else {
            return ConversingAgent(id: link.id, place: link.computer ?? "", link: link, outcome: link.outcome,
                                   text: link.text)
        }
        guard var agent = local(link.agent, id: link.id) else { return nil }
        agent.link = link
        agent.outcome = outcome(of: link)
        agent.text = orchestrator.followed.reports[link.agent]?.text ?? link.text
        return agent
    }

    private func local(_ terminal: String, id: String? = nil) -> ConversingAgent? {
        let tab = TabID(rawValue: terminal)
        guard let (project, pane) = workspace?.document.paneHolding(tab) else { return nil }
        return ConversingAgent(id: id ?? terminal, tab: pane.tabs.first { $0.id == tab }, pane: pane.id,
                               place: project.name)
    }

    private func outcome(of link: AgentLink) -> AgentOutcome? {
        let tab = TabID(rawValue: link.agent)
        guard terminals.states[tab] == .running else { return .stopped }
        let activity = terminals.activity[tab]
        if activity == .needsInput { return .needsPerson }
        if activity == .working { return nil }
        let reported = orchestrator.followed.reports[link.agent]?.outcome ?? link.outcome
        return reported ?? (activity == .done ? .turnOver : nil)
    }
}
