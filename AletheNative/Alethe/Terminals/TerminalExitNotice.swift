import AletheAgents
import AletheModel
import Foundation

struct TerminalExitNotice: Equatable {
    var symbol = "arrow.clockwise"
    var title: String
    var detail: String?
    var error: String?
    var hints: [String] = []
    var missingCommand: String?
    private var explainsFailure = false

    init(state: TerminalRegistry.State?, tab: PaneTab, keepsConversation: Bool) {
        let agent = AgentLabels.name(for: tab.agent)
        title = String(localized: "pane.web.processEnded")
        if case .notFound(let command) = state {
            symbol = "magnifyingglass"
            title = format("pane.web.cliMissing", agent)
            detail = format("pane.web.cliMissingDetail", command)
            missingCommand = command
            explainsFailure = true
        } else if case .failed(let message) = state {
            symbol = "exclamationmark.triangle"
            title = String(localized: "pane.web.launchFailed")
            error = message
            hints = [String(localized: "pane.web.launchFailedHint")]
            explainsFailure = true
        } else if case .exitedImmediately(let code) = state {
            symbol = "exclamationmark.triangle"
            title = format("pane.web.exitedImmediately", agent, Int(code))
            hints = [String(localized: "pane.web.exitedImmediatelyHint")]
            missingCommand = Self.command(of: tab)
            explainsFailure = true
        }
        if explainsFailure, keepsConversation {
            hints.append(String(localized: "pane.web.conversationKept"))
        }
    }

    static func command(of tab: PaneTab) -> String {
        AgentRegistry.builtin.descriptor(for: AgentKind(rawValue: tab.agent))?.cliCommand ?? tab.agent
    }
}
