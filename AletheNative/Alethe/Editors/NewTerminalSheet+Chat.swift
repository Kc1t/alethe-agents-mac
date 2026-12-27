import AletheAgents
import AletheChat
import AletheModel
import SwiftUI

extension NewTerminalSheet {
    private static let modeKey = "newTerminal.web.lastMode"
    private static let orchestrationKey = "newTerminal.web.lastOrchestration"

    func keepAllowedAgent() {
        if !modeAgents.contains(agent) { agent = modeAgents.first ?? agent }
    }

    func restoreChoices() {
        guard canChat else { return }
        let defaults = UserDefaults.standard
        mode = defaults.string(forKey: Self.modeKey) == SessionMode.chat.rawValue ? .chat : .terminal
        let choice = defaults.string(forKey: Self.orchestrationKey) ?? "off"
        orchestrate = choice != "off"
        withBoard = choice == "board"
        keepAllowedAgent()
    }

    func rememberChoices() {
        guard canChat else { return }
        UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey)
        let style = withBoard ? "board" : "minimal"
        UserDefaults.standard.set(orchestrate ? style : "off", forKey: Self.orchestrationKey)
    }

    func addChat(in project: Project, folder: String) {
        let conversation = ChatIdentifier.make()
        let start = ChatStart(agent: agent == .codex ? .codex : .claude,
                              permissionMode: unrestricted ? .bypassPermissions : .standard,
                              folder: folder, projectId: project.id.rawValue)
        if orchestrating, !environment.features.isOn(.orchestrator) {
            environment.preferences?.update { $0.features.set(.orchestrator, on: true) }
        }
        let grid = gridChoice
        let board = opensBoard
        workspace.update(undoManager: undoManager, actionName: String(localized: "undo.addContent")) {
            $0.showGrid(for: grid, in: project.id)
            let chat = $0.addPane(to: project.id, content: .chat(conversationId: conversation))
            guard board, let chat, let canvas = $0.addPane(to: project.id, content: .orchestrator) else { return }
            $0.updateProject(project.id) { $0.groupPanes([chat, canvas], kind: "orchestration", plannerId: chat) }
            $0.workspace.focusedPaneID = chat
        }
        Task { await environment.contentPanes.chats.start(conversation, with: start, environment: environment) }
        environment.preferences?.update { $0.lastAgent = agent.rawValue }
        if !createMore || opensBoard { close() }
    }
}
