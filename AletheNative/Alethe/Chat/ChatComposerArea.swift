import AletheChat
import AletheDesign
import AletheOrchestrator
import SwiftUI

struct ChatComposerArea: View {
    let conversationId: String
    let snapshot: ChatSessionSnapshot?
    let isFocused: Bool
    let insert: ChatDraftInsert
    let actions: ChatPaneActions
    let dockWidth: CGFloat
    let onInsert: @MainActor (String) -> Void
    let onNewConversation: @MainActor () -> Void
    let onHistory: @MainActor () -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @State private var toolsOpen = false

    private var chats: ChatPaneSessions { environment.contentPanes.chats }
    private var session: ChatSession? { actions.session }
    private var agent: ChatAgent { actions.agent }
    private var folder: String { actions.folder }
    private var busy: Bool { snapshot?.live.busy ?? false }
    private var catalog: ChatCatalogs.Entry {
        agent == .claude ? chats.catalogs.entry(folder) : ChatCatalogs.Entry()
    }
    private var catalogKey: String { "\(folder)|\(agent.rawValue)|\(session != nil)" }

    private var choices: ChatOptionChoices? {
        let codex = chats.catalogs.codexModels
        return snapshot.map { ChatOptionChoices(conversation: $0.conversation, catalog: catalog.catalog, codex: codex) }
    }

    private var commands: [ChatSlashCommand] {
        ChatPaneCommands(actions: actions, snapshot: snapshot, choices: choices, catalog: catalog.catalog,
                         skills: chats.catalogs.codexSkills, orchestrates: environment.features.isOn(.orchestrator),
                         onNew: onNewConversation, onTools: { toolsOpen = true }, onHistory: onHistory,
                         onInsert: onInsert, onReload: reloadCatalog).all
    }

    private var history: [String] {
        (snapshot?.conversation.messages ?? []).compactMap { message in
            guard case .user(let prompt) = message else { return nil }
            return prompt.text
        }
    }

    private var state: ChatComposerState {
        ChatComposerState(busy: busy, focused: isFocused,
                          canSend: snapshot?.conversation.openedInTerminalAt == nil)
    }

    var body: some View {
        let barWidth = min(dockWidth, metrics.size(ChatLayout.column))
        VStack(spacing: metrics.size(8)) {
            if toolsOpen {
                ChatMcpCard(agent: agent, session: session, catalog: catalog,
                            onReload: { Task { await reloadCatalog() } }, onClose: { toolsOpen = false })
                    .padding(.bottom, metrics.size(8))
            }
            ChatComposerView(draftKey: "grid:\(conversationId)", folder: folder, state: state,
                             onSend: { actions.send($0, attachments: $1) }, onStop: interrupt,
                             onCycleMode: cycleMode, commands: commands, history: history, insert: insert,
                             options: {
                if let snapshot, let choices {
                    ChatOptionBar(conversation: snapshot.conversation, choices: choices, actions: optionActions)
                }
            }, status: {
                if let context = snapshot?.conversation.context {
                    ChatContextMeter(context: context, onCompact: busy ? nil : actions.compact)
                }
                if barWidth > metrics.size(ChatBarStage.last) { ChatFolderLabel(folder: folder) }
            }, queue: {
                ChatQueueView(conversationId: conversationId)
            })
        }
        .environment(\.chatBarWidth, barWidth)
        .task(id: catalogKey) { await loadCatalog() }
        .task(id: agent) { await loadCodex() }
    }

    private var optionActions: ChatOptionActions {
        let session = session
        return ChatOptionActions(
            model: { model in Task { await session?.setModel(model) } },
            effort: { level in Task { await session?.setEffort(level) } },
            mode: { mode in Task { await session?.setPermissionMode(ChatPermissionMode(rawValue: mode)) } })
    }

    private func interrupt() {
        let session = session
        Task { await session?.interrupt() }
    }

    private func cycleMode() {
        guard let session, let mode = snapshot?.conversation.permissionMode else { return }
        Task { await session.setPermissionMode(ChatOptions.mode(after: mode)) }
    }

    private func loadCatalog() async {
        guard agent == .claude, let session else { return }
        await chats.catalogs.load(folder, program: session.program(for: .claude))
    }

    private func reloadCatalog() async {
        guard agent == .claude, let session else { return }
        await chats.catalogs.reload(folder, program: session.program(for: .claude))
    }

    private func loadCodex() async {
        guard agent == .codex else { return }
        let orchestrator = environment.orchestrator
        await chats.catalogs.loadCodexSkills()
        await chats.catalogs.loadCodexModels { await orchestrator.codexModelChoices().models }
    }
}

struct ChatFolderLabel: View {
    let folder: String
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatWidth) private var width
    @Environment(\.chatBarWidth) private var barWidth

    private var short: String {
        let parts = folder.split(separator: "/")
        guard parts.count > 3 else { return folder }
        return ([parts[0], "…"] + parts.suffix(2)).joined(separator: "/")
    }

    private var folded: Bool {
        barWidth <= metrics.size(ChatBarStage.first) || width <= metrics.size(ChatLayout.tight)
    }

    var body: some View {
        HStack(spacing: metrics.size(6)) {
            WebIcon("folder.fill").webProfileSized(13)
            if !folded {
                Text(verbatim: short)
                    .font(metrics.monoFont(size: 11))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .foregroundStyle(theme[.fgFaint])
        .padding(.horizontal, metrics.size(8))
        .frame(height: metrics.size(28))
        .layoutPriority(-1)
        .help(Text(verbatim: folder))
    }
}
