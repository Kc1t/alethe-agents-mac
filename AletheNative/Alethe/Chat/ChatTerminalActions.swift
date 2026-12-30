import AletheChat
import AletheModel
import AppKit
import UniformTypeIdentifiers

@MainActor
enum ChatTerminalActions {
    static func chatSession(of tab: PaneTab, in pane: Pane, project: Project,
                            environment: AppEnvironment) -> ChatSessionImport? {
        guard tab.worktreeAgentID == nil else { return nil }
        return resumable(tab, in: pane, project: project, environment: environment)
    }

    static func isBlockedByWorktree(_ tab: PaneTab, in pane: Pane, project: Project,
                                    environment: AppEnvironment) -> Bool {
        tab.worktreeAgentID != nil && resumable(tab, in: pane, project: project, environment: environment) != nil
    }

    private static func resumable(_ tab: PaneTab, in pane: Pane, project: Project,
                                  environment: AppEnvironment) -> ChatSessionImport? {
        guard pane.content.isTerminal else { return nil }
        let named = tab.title ?? environment.terminals.titles[tab.id]
        let session = ChatTerminalSwitch.session(agent: tab.agent, sessionId: tab.sessionID,
                                                 cwd: tab.workingDirectory ?? project.folder,
                                                 projectId: project.id.rawValue, title: named)
        return ChatTerminalSwitch.canSwitch(tabCount: pane.tabs.count, session: session) ? session : nil
    }

    static func switchToChat(_ session: ChatSessionImport, tab: TabID, pane: PaneID, environment: AppEnvironment) {
        let chats = environment.contentPanes.chats
        guard chats.loadStore(environment) != nil else { return }
        let pending = ChatIdentifier.make()
        environment.terminals.close(tab)
        show(pending, in: pane, environment: environment)
        let held = isHeld(session.sessionId, environment: environment)
        let importing = chats.beginSwitch(session, as: pending, reclaiming: held ? .keepLocked : .reclaim,
                                          environment: environment)
        Task {
            guard let id = await importing.value, id != pending else { return }
            let shown = environment.workspace?.document.projects.flatMap(\.panes).filter { $0.id != pane }
                .compactMap(\.content.chatConversationId) ?? []
            let outcome = ChatTerminalSwitch.outcome(found: id, pending: pending, shownElsewhere: Set(shown))
            guard outcome.closesPane else {
                show(outcome.conversationId, in: pane, environment: environment)
                return
            }
            environment.workspace?.update { $0.closePane(pane) }
        }
    }

    private static func show(_ conversationId: String, in pane: PaneID, environment: AppEnvironment) {
        environment.workspace?.update { document in
            document.updatePane(pane) { switched in
                switched.content = .chat(conversationId: conversationId)
                switched.tabs = []
                switched.activeTabID = nil
            }
        }
    }

    static func openInTerminal(_ conversation: ChatConversation, typing input: String? = nil,
                               environment: AppEnvironment) {
        guard ChatTerminalSwitch.canOpenInTerminal(conversation, busy: false),
              let projectId = conversation.projectId, let sessionId = conversation.sessionId else { return }
        let session = environment.contentPanes.chats.session(conversation.id)
        Task {
            guard await session?.release() ?? true else { return }
            let tab = PaneTab(agent: conversation.agent.rawValue, title: ChatTerminalSwitch.terminalTitle(conversation),
                              workingDirectory: conversation.cwd, sessionID: sessionId, initialPrompt: input)
            environment.workspace?.update { $0.addPane(to: ProjectID(rawValue: projectId), tab: tab) }
            environment.showingHome = false
        }
    }

    static func continueInChat(_ session: ChatSessionImport, project: Project, environment: AppEnvironment) {
        let chats = environment.contentPanes.chats
        guard chats.loadStore(environment) != nil else { return }
        let pending = ChatIdentifier.make()
        let held = isHeld(session.sessionId, environment: environment)
        let importing = chats.beginSwitch(session, as: pending, reclaiming: held ? .keepLocked : .reclaim,
                                          environment: environment)
        Task {
            guard let id = await importing.value else { return }
            ChatOrchestrationActions.show(.chat(conversationId: id), in: project, environment: environment)
            environment.showingHome = false
        }
    }

    static func holdsSession(_ conversation: ChatConversation, environment: AppEnvironment) -> Bool {
        isHeld(conversation.sessionId, environment: environment)
    }

    private static func isHeld(_ sessionId: String?, environment: AppEnvironment) -> Bool {
        let live = environment.workspace?.document.projects.flatMap(\.panes)
            .filter { $0.content.isTerminal && !$0.isDisabled }
            .flatMap(\.tabs)
            .filter { tab in environment.terminals.states[tab.id].map { $0 == .running } ?? true }
            .map(\.sessionID) ?? []
        return ChatTerminalSwitch.isHeld(sessionId, byTerminals: live)
    }

    static func continueIn(_ agent: ChatAgent, from conversation: ChatConversation, pane: PaneID,
                           environment: AppEnvironment) {
        Task {
            guard let id = await environment.contentPanes.chats.continuation(of: conversation, in: agent,
                                                                              environment: environment)
            else { return }
            environment.workspace?.update { $0.updatePane(pane) { $0.content = .chat(conversationId: id) } }
        }
    }

    static func export(_ conversation: ChatConversation) {
        let panel = NSSavePanel()
        panel.title = String(localized: "chat.more.export")
        panel.nameFieldStringValue = ChatConversationMoves.exportFileName(conversation.title)
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let agent = conversation.agent == .codex ? "Codex" : "Claude"
        let markdown = ChatFormat.conversationMarkdown(conversation, user: String(localized: "chat.more.you"),
                                                       agent: agent)
        do {
            try Data(markdown.utf8).write(to: url, options: .atomic)
        } catch {
            let alert = NSAlert()
            alert.messageText = String(localized: "chat.more.exportFailed")
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }
}
