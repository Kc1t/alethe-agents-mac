import AletheChat
import AletheDesign
import AletheOrchestrator
import SwiftUI

struct ChatComposerArea: View {
    let conversationId: String
    let folder: String
    let snapshot: ChatSessionSnapshot?
    let isFocused: Bool
    let onSend: (String, [ChatAttachment]) -> Void
    let onStop: () -> Void
    let onNewConversation: () -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @State private var toolsOpen = false

    private var chats: ChatPaneSessions { environment.contentPanes.chats }
    private var session: ChatSession? { chats.session(conversationId) }
    private var agent: ChatAgent { snapshot?.conversation.agent ?? .claude }
    private var workFolder: String { snapshot?.conversation.cwd ?? folder }
    private var catalog: ChatCatalogs.Entry {
        agent == .claude ? chats.catalogs.entry(workFolder) : ChatCatalogs.Entry()
    }
    private var catalogKey: String { "\(workFolder)|\(agent.rawValue)|\(session != nil)" }

    private var choices: ChatOptionChoices? {
        let codex = chats.catalogs.codexModels
        return snapshot.map { ChatOptionChoices(conversation: $0.conversation, catalog: catalog.catalog, codex: codex) }
    }

    private var commands: [ChatSlashCommand] {
        ChatPaneCommands(snapshot: snapshot, choices: choices, catalog: catalog.catalog, session: session,
                         folder: workFolder, onNew: onNewConversation, onTools: { toolsOpen = true }).all
    }

    var body: some View {
        VStack(spacing: 0) {
            if toolsOpen {
                ChatMcpCard(agent: agent, session: session, catalog: catalog,
                            onReload: { Task { await reloadCatalog() } }, onClose: { toolsOpen = false })
                    .padding([.horizontal, .top], metrics.space(.m))
            }
            ChatComposerView(draftKey: "grid:\(conversationId)", folder: folder,
                             state: ChatComposerState(busy: snapshot?.live.busy ?? false, error: snapshot?.error,
                                                      focused: isFocused),
                             onSend: onSend, onStop: onStop, commands: commands)
            if let snapshot, let choices {
                ChatOptionBar(conversation: snapshot.conversation, choices: choices, actions: actions)
            }
        }
        .task(id: catalogKey) { await loadCatalog() }
        .task(id: agent) { await loadCodexModels() }
    }

    private var actions: ChatOptionActions {
        let session = session
        return ChatOptionActions(
            model: { model in Task { await session?.setModel(model) } },
            effort: { level in Task { await session?.setEffort(level) } },
            mode: { mode in Task { await session?.setPermissionMode(ChatPermissionMode(rawValue: mode)) } },
            tools: { toolsOpen.toggle() })
    }

    private func loadCatalog() async {
        guard agent == .claude, let session else { return }
        await chats.catalogs.load(workFolder, program: session.program(for: .claude))
    }

    private func reloadCatalog() async {
        guard agent == .claude, let session else { return }
        await chats.catalogs.reload(workFolder, program: session.program(for: .claude))
    }

    private func loadCodexModels() async {
        guard agent == .codex else { return }
        let orchestrator = environment.orchestrator
        await chats.catalogs.loadCodexModels { await orchestrator.codexModelChoices().models }
    }
}
