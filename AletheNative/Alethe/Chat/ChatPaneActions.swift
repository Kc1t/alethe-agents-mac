import AletheChat
import AletheModel
import AppKit

@MainActor
struct ChatPaneActions {
    let conversationId: String
    let pane: PaneID
    let project: Project
    let environment: AppEnvironment

    private var chats: ChatPaneSessions { environment.contentPanes.chats }
    var session: ChatSession? { chats.session(conversationId) }
    var conversation: ChatConversation? { chats.snapshots[conversationId]?.conversation }
    var agent: ChatAgent { conversation?.agent ?? .claude }
    var folder: String { conversation?.cwd ?? project.folder }
    private var target: ProjectID { conversation?.projectId.map { ProjectID(rawValue: $0) } ?? project.id }

    func toast(_ title: String, _ body: String = "") {
        environment.notifier.post(title: title, body: body, agent: agent.rawValue)
    }

    func send(_ text: String, attachments: [ChatAttachment] = []) {
        Task {
            if session == nil { await chats.begin(conversationId, in: project, environment: environment) }
            await session?.submit(text, attachments: attachments)
        }
    }

    func rewind(to messageId: String, insert: @escaping @MainActor (String) -> Void) {
        guard let session else { return }
        let agent = agent
        Task {
            do {
                guard let text = try await session.rewind(to: messageId) else { return }
                environment.workspace?.update { $0.focusWebPane(pane) }
                insert(text)
            } catch {
                toast(String(localized: "chat.rewindFailed"), ChatErrorText.text("\(error)", agent: agent))
            }
        }
    }

    var compact: (@MainActor () -> Void)? {
        guard let session, conversation?.sessionId != nil else { return nil }
        let agent = agent
        return {
            guard agent == .codex else {
                send("/compact")
                return
            }
            Task {
                do {
                    try await session.compact()
                } catch {
                    toast(String(localized: "chat.slash.compact"), ChatErrorText.text("\(error)", agent: agent))
                }
            }
        }
    }

    func openInTerminal(typing input: String? = nil) {
        guard let conversation else { return }
        ChatTerminalActions.openInTerminal(conversation, typing: input, environment: environment)
    }

    func runInTerminal(_ input: String, withSession: Bool) {
        if withSession, let conversation, ChatTerminalSwitch.canOpenInTerminal(conversation, busy: false) {
            openInTerminal(typing: input)
            return
        }
        open(PaneTab(agent: agent.rawValue, title: Self.shortTitle(input), workingDirectory: folder,
                     initialPrompt: input))
    }

    func signIn() {
        let title = format("chat.signIn", ChatText.name(agent))
        open(PaneTab(agent: agent.rawValue, title: Self.shortTitle(title), workingDirectory: folder))
    }

    func quickShell() {
        let tab = PaneTab(agent: "shell", workingDirectory: folder)
        environment.workspace?.update { document in
            guard let shell = document.addPane(to: target, tab: tab) else { return }
            document.focusWebPane(shell)
        }
        environment.showingHome = false
    }

    func reloadPlugins(then reloadCatalog: @escaping @MainActor () async -> Void) {
        Task {
            let result = await session?.reloadPlugins() ?? .notRunning
            report(result)
            if case .busy = result { return }
            if case .failed = result { return }
            await reloadCatalog()
        }
    }

    func copy(_ reply: String) {
        copyToPasteboard(reply)
        toast(String(localized: "chat.slash.copied"))
    }

    private func report(_ result: ChatPluginReload) {
        let failed = String(localized: "chat.slash.pluginsFailed")
        let done = String(localized: "chat.slash.pluginsReloaded")
        if case .reloaded(let plugins, let errors) = result {
            toast(done, errors > 0 ? format("chat.slash.pluginsWithErrors", plugins, errors)
                : format("chat.slash.pluginsActive", plugins))
        } else if case .failed(let reason) = result {
            toast(failed, reason)
        } else if result == .busy {
            toast(failed, String(localized: "chat.slash.pluginsBusy"))
        } else {
            toast(done, String(localized: "chat.slash.pluginsNextMessage"))
        }
    }

    private func open(_ tab: PaneTab) {
        environment.workspace?.update { $0.addPane(to: target, tab: tab) }
        environment.showingHome = false
    }

    private static func shortTitle(_ text: String) -> String { String(text.prefix(32)) }
}
