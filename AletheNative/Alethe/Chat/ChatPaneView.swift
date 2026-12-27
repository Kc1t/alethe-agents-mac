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
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var agent = ChatAgent.claude
    @State private var fullAccess = false
    @State private var finding = false
    @State private var findFocus = 0
    @State private var lightbox = ChatLightbox()

    private var chats: ChatPaneSessions { environment.contentPanes.chats }
    private var snapshot: ChatSessionSnapshot? { chats.snapshots[conversationId] }

    var body: some View {
        VStack(spacing: 0) {
            ChatPaneHeader(snapshot: snapshot, isFocused: isFocused, onStop: interrupt, onClose: onClose,
                           paneID: paneID, projectId: project.id.rawValue, onOpen: open,
                           onFind: findAction)
            Divider()
            thread
            pendingApproval
            terminalBanner
            footer
                .disabled(isInTerminal || isSwitching)
        }
        .background(theme[.bgSunken])
        .environment(\.chatLightbox, lightbox)
        .sheet(item: $lightbox.image) { image in
            ChatLightboxView(image: image) { lightbox.image = nil }
        }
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
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ChatStartView(agent: $agent, fullAccess: $fullAccess)
        }
    }

    @ViewBuilder private var pendingApproval: some View {
        if let approval = snapshot?.approvals.first {
            approvalCard(approval, waiting: max(0, (snapshot?.approvals.count ?? 1) - 1))
                .padding(.horizontal, metrics.space(.m))
                .id(approval.requestId)
        }
    }

    @ViewBuilder private var footer: some View {
        if let snapshot { ChatOrchestrationBar(context: orchestration(snapshot)) }
        ChatQueueView(conversationId: conversationId)
        ChatComposerArea(conversationId: conversationId, folder: project.folder, snapshot: snapshot,
                         isFocused: isFocused, onSend: send, onStop: interrupt,
                         onNewConversation: { onNewConversation(ChatIdentifier.make()) })
    }

    private var isInTerminal: Bool { snapshot?.conversation.openedInTerminalAt != nil }
    private var isSwitching: Bool { snapshot == nil && chats.switching.contains(conversationId) }

    private func open(_ id: String) {
        if let conversation = snapshot?.conversation {
            agent = conversation.agent
            fullAccess = conversation.permissionMode == .bypassPermissions
        }
        onNewConversation(id)
    }

    @ViewBuilder private var terminalBanner: some View {
        if let conversation = snapshot?.conversation, isInTerminal {
            ChatTerminalBanner(conversation: conversation)
        }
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
            onNewConversation(ChatIdentifier.make())
            return
        }
        await chats.attach(conversationId, pane: paneID, environment: environment)
    }

    private func orchestration(_ snapshot: ChatSessionSnapshot) -> ChatOrchestrationContext {
        ChatOrchestrationActions.context(snapshot, project: project, environment: environment) {
            send($0, attachments: [])
        }
    }

    private var start: ChatStart {
        ChatStart(agent: agent, permissionMode: fullAccess ? .bypassPermissions : .standard,
                  folder: project.folder, projectId: project.id.rawValue)
    }

    private func send(_ text: String, attachments: [ChatAttachment]) {
        let start = start
        Task {
            if chats.session(conversationId) == nil {
                await chats.start(conversationId, with: start, environment: environment)
            }
            await chats.session(conversationId)?.submit(text, attachments: attachments)
        }
    }

    @ViewBuilder
    private func approvalCard(_ approval: ChatApproval, waiting: Int) -> some View {
        if approval.questions != nil {
            ChatQuestionCard(approval: approval, isFocused: isFocused) { answer(approval, with: $0) }
        } else {
            ChatApprovalCard(approval: approval, waiting: waiting, isFocused: isFocused) { answer(approval, with: $0) }
        }
    }

    private func answer(_ approval: ChatApproval, with answer: ChatApprovalAnswer) {
        guard let session = chats.session(conversationId) else { return }
        Task { await session.answer(approval.requestId, with: answer) }
    }

    private func interrupt() {
        guard let session = chats.session(conversationId) else { return }
        Task { await session.interrupt() }
    }
}
