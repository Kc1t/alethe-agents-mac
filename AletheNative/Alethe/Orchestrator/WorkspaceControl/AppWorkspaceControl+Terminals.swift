import AletheAgents
import AletheModel
import AletheOrchestrator
import AletheTerminal
import Foundation

extension AppWorkspaceControl {
    func type(_ message: String, into id: TabID) async -> Bool {
        guard let terminals = environment?.terminals, terminals.states[id] == .running,
              let view = terminals.view(for: id), let agent = try? locate(id).tab.agent,
              typing.insert(id).inserted else { return false }
        defer { typing.remove(id) }
        let style: PromptDelivery.Style = agent == AgentKind.opencode.rawValue ? .typeAndConfirm : .paste
        return await view.deliverPrompt(message, style: style) { [weak terminals] isFirst in
            await terminals?.mayType(into: id, isFirst: isFirst) == true
        }
    }

    func isAsking(_ tab: PaneTab, on view: TerminalPaneView) -> Bool {
        guard AgentKind(rawValue: tab.agent) != .shell else { return false }
        return questions.isOpen(in: tab.id.rawValue, quietFor: view.quietFor) { view.viewportText() }
    }

    func state(of tab: TabID, in terminals: TerminalRegistry) -> ControlledTerminal.State {
        ControlledTerminal.State.shown(terminals.states[tab].map(Self.known),
                                       isPreparing: terminals.preparing.contains(tab),
                                       isHibernated: terminals.hibernated.contains(tab))
    }

    private static func known(_ state: TerminalRegistry.State) -> ControlledTerminal.State {
        if state == .running { return .running }
        if case .exited = state { return .exited }
        if case .exitedImmediately = state { return .exited }
        return state == .forceKilled ? .exited : .failed
    }
}
