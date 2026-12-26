import AletheChat
import AletheModel
import AppKit
import UniformTypeIdentifiers

@MainActor
enum ChatTerminalActions {
    static func chatSession(of tab: PaneTab, in pane: Pane, project: Project,
                            environment: AppEnvironment) -> ChatSessionImport? {
        guard pane.content.isTerminal else { return nil }
        let session = ChatTerminalSwitch.session(agent: tab.agent, sessionId: tab.sessionID,
                                                 cwd: tab.workingDirectory ?? project.folder,
                                                 projectId: project.id.rawValue,
                                                 title: environment.terminals.displayName(of: tab))
        return ChatTerminalSwitch.canSwitch(tabCount: pane.tabs.count, session: session) ? session : nil
    }

    static func switchToChat(_ session: ChatSessionImport, tab: TabID, pane: PaneID, environment: AppEnvironment) {
        let pending = ChatIdentifier.make()
        environment.terminals.close(tab)
        show(pending, in: pane, environment: environment)
        Task {
            guard let id = await environment.contentPanes.chats.continueSession(session, as: pending,
                                                                                environment: environment),
                  id != pending else { return }
            let shown = environment.workspace?.document.projects.contains { project in
                project.panes.contains { $0.id != pane && $0.content.chatConversationId == id }
            } == true
            guard shown else {
                show(id, in: pane, environment: environment)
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

    static func openInTerminal(_ conversation: ChatConversation, environment: AppEnvironment) {
        guard ChatTerminalSwitch.canOpenInTerminal(conversation, busy: false),
              let projectId = conversation.projectId, let sessionId = conversation.sessionId else { return }
        let session = environment.contentPanes.chats.session(conversation.id)
        Task {
            await session?.release()
            let tab = PaneTab(agent: conversation.agent.rawValue, title: ChatTerminalSwitch.terminalTitle(conversation),
                              workingDirectory: conversation.cwd, sessionID: sessionId)
            environment.workspace?.update { $0.addPane(to: ProjectID(rawValue: projectId), tab: tab) }
            environment.showingHome = false
        }
    }

    static func holdsSession(_ conversation: ChatConversation, environment: AppEnvironment) -> Bool {
        let running = environment.workspace?.document.projects.flatMap(\.panes).flatMap(\.tabs)
            .filter { environment.terminals.states[$0.id] == .running }
            .map(\.sessionID) ?? []
        return ChatTerminalSwitch.isHeld(conversation.sessionId, byTerminals: running)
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
