import AletheChat
import AletheDesign
import AletheModel
import AppKit
import SwiftUI

struct ChatPaneView: View {
    let conversationId: String
    let paneID: PaneID
    let project: Project
    let isFocused: Bool
    let onClose: () -> Void
    let onNewConversation: (String) -> Void
    var onDrag: (CGSize?) -> Void = { _ in }
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var finding = false
    @State private var findFocus = 0
    @State private var historyRequest = 0
    @State private var lightbox = ChatLightbox()
    @State private var width: CGFloat = 1_000
    @State private var insert = ChatDraftInsert()

    private var chats: ChatPaneSessions { environment.contentPanes.chats }
    private var snapshot: ChatSessionSnapshot? { chats.snapshots[conversationId] }
    private var actions: ChatPaneActions {
        ChatPaneActions(conversationId: conversationId, pane: paneID, project: project, environment: environment)
    }

    var body: some View {
        VStack(spacing: 0) {
            ChatPaneHeader(snapshot: snapshot, isFocused: isFocused, onClose: onClose, paneID: paneID,
                           project: project, actions: actions, onOpen: onNewConversation, onNew: startNew,
                           onDrag: onDrag, historyRequest: historyRequest, finding: finding, onFind: findAction)
            thread
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            dock
        }
        .background(theme[.bg])
        .overlay {
            if let image = lightbox.image { ChatLightboxView(image: image) { lightbox.image = nil } }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .environment(\.chatWidth, width)
        .environment(\.chatActions, threadActions)
        .environment(\.chatLightbox, lightbox)
        .task(id: conversationId) { await attach() }
        .onDisappear { chats.hide(conversationId) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pane.chat")
    }

    @ViewBuilder private var thread: some View {
        if let snapshot {
            ChatFindThread(snapshot: snapshot, project: project, finding: $finding, focusRequest: findFocus)
                .environment(\.chatOrchestration, orchestration(snapshot))
        } else if isSwitching {
            AletheActivitySpinner(.fgMuted).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Color.clear
        }
    }

    private var dock: some View {
        let narrow = width <= metrics.size(ChatLayout.narrow)
        return VStack(spacing: metrics.size(8)) {
            if let snapshot {
                ChatDockNotices(snapshot: snapshot, actions: actions)
                ChatOrchestrationBar(context: orchestration(snapshot))
                let todos = ChatTodos.current(snapshot.conversation)
                if !todos.isEmpty, snapshot.live.busy || todos.contains(where: { $0.status != .completed }) {
                    ChatTodosCard(todos: todos)
                }
                if let approval = snapshot.approvals.first {
                    approvalCard(approval, waiting: snapshot.approvals.count - 1)
                        .id(approval.requestId)
                        .padding(.bottom, metrics.size(10))
                }
            }
            ChatComposerArea(conversationId: conversationId, snapshot: snapshot, isFocused: isFocused,
                             insert: insert, actions: actions, dockWidth: width - metrics.size(narrow ? 24 : 56),
                             onInsert: { write($0) }, onNewConversation: startNew, onHistory: { historyRequest += 1 })
                .disabled(isSwitching)
        }
        .frame(maxWidth: metrics.size(ChatLayout.column))
        .padding(.horizontal, metrics.size(narrow ? 12 : 28))
        .padding(.bottom, metrics.size(narrow ? 10 : 14))
        .frame(maxWidth: .infinity)
    }

    private var threadActions: ChatThreadActions {
        let actions = actions
        var thread = ChatThreadActions(retry: retryAction)
        thread.edit = { write($0) }
        thread.signIn = { actions.signIn() }
        thread.openSource = { onNewConversation($0) }
        guard !isInTerminal else { return thread }
        thread.rewind = { message in actions.rewind(to: message) { write($0) } }
        return thread
    }

    private var retryAction: (@MainActor () -> Void)? {
        guard let snapshot, !snapshot.live.busy, !isInTerminal,
              let prompt = ChatRewind.lastPrompt(snapshot.conversation) else { return nil }
        return { actions.send(prompt.text, attachments: prompt.attachments ?? []) }
    }

    private var isInTerminal: Bool { snapshot?.conversation.openedInTerminalAt != nil }
    private var isSwitching: Bool { snapshot == nil && chats.switching.contains(conversationId) }

    private func write(_ text: String) {
        insert = ChatDraftInsert(text: text, nonce: insert.nonce + 1)
    }

    private func startNew() {
        onNewConversation(chats.planNext(after: conversationId, in: project))
    }

    private var findAction: (() -> Void)? {
        guard snapshot != nil else { return nil }
        return { toggleFind() }
    }

    private func toggleFind() {
        if !finding {
            finding = true
        } else if NSApp.currentEvent?.type == .keyDown {
            findFocus += 1
        } else {
            finding = false
        }
    }

    private func attach() async {
        guard !conversationId.isEmpty else {
            startNew()
            return
        }
        await chats.attach(conversationId, pane: paneID, environment: environment)
        await chats.begin(conversationId, in: project, environment: environment)
    }

    private func orchestration(_ snapshot: ChatSessionSnapshot) -> ChatOrchestrationContext {
        ChatOrchestrationActions.context(snapshot, project: project, environment: environment) { actions.send($0) }
    }

    @ViewBuilder
    private func approvalCard(_ approval: ChatApproval, waiting: Int) -> some View {
        if approval.questions != nil {
            ChatQuestionCard(approval: approval, waiting: waiting, isFocused: isFocused) { answer(approval, with: $0) }
        } else {
            ChatApprovalCard(approval: approval, waiting: waiting, isFocused: isFocused) { answer(approval, with: $0) }
                .environment(\.chatFolder, actions.folder)
        }
    }

    private func answer(_ approval: ChatApproval, with answer: ChatApprovalAnswer) {
        guard let session = actions.session else { return }
        Task { await session.answer(approval.requestId, with: answer) }
    }
}
