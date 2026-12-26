import AletheAgents
import AletheModel
import Foundation

extension TerminalRegistry {
    func exitAction(of tab: PaneTab, code: Int32) -> AgentExitAction {
        guard let launch = launches[tab.id] else { return .exited }
        return AgentExit(kind: AgentKind(rawValue: tab.agent), resumed: launch.resumed,
                         alreadyRetried: retriedFresh.contains(tab.id), elapsed: .now - launch.startedAt,
                         code: code).action
    }

    func exitState(_ action: AgentExitAction, of tab: PaneTab, code: Int32) -> State {
        if action == .cliMissing {
            return .notFound(command: TerminalExitNotice.command(of: tab))
        }
        return action == .exitedImmediately ? .exitedImmediately(code: code) : .exited(code: code)
    }

    func launchResumed(_ tab: TabID) -> Bool {
        launches[tab]?.resumed ?? false
    }
}
