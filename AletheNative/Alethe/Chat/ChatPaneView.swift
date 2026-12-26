import AletheChat
import AletheDesign
import AletheModel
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
    @State private var findProgress = ChatFindProgress()
    @State private var lightbox = ChatLightbox()

    private var chats: ChatPaneSessions { environment.contentPanes.chats }
    private var snapshot: ChatSessionSnapshot? { chats.snapshots[conversationId] }

    var body: some View {
        VStack(spacing: 0) {
            ChatPaneHeader(snapshot: snapshot, isFocused: isFocused, onStop: interrupt, onClose: onClose,
                           onFind: snapshot == nil ? nil : { finding = true })
            Divider()
            if let snapshot {
                let messages = snapshot.conversation.messages
                let matches = finding ? ChatFind.matches(in: messages, query: findProgress.query) : []
                if finding {
                    ChatFindBar(progress: $findProgress, matches: matches) {
                        finding = false
                        findProgress = ChatFindProgress()
                    }
                    Divider()
                }
                ChatThreadView(snapshot: snapshot, find: finding ? focus(in: matches) : nil)
                    .chatLinks(environment, project: project, cwd: snapshot.conversation.cwd)
            } else {
                ChatStartView(agent: $agent, fullAccess: $fullAccess)
            }
            if let approval = snapshot?.approvals.first {
                approvalCard(approval, waiting: max(0, (snapshot?.approvals.count ?? 1) - 1))
                    .padding(.horizontal, metrics.space(.m))
                    .id(approval.requestId)
            }
            ChatComposerView(draftKey: "grid:\(conversationId)", folder: project.folder,
                             state: ChatComposerState(busy: snapshot?.live.busy ?? false, error: snapshot?.error,
                                                      focused: isFocused),
                             onSend: send, onStop: interrupt)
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

    private func focus(in matches: [String]) -> ChatFindFocus {
        let current = findProgress.current(in: matches)
        return ChatFindFocus(query: findProgress.query, messageId: current.map { matches[$0] }, index: current)
    }

    private func attach() async {
        guard !conversationId.isEmpty else {
            onNewConversation(ChatIdentifier.make())
            return
        }
        await chats.attach(conversationId, pane: paneID, environment: environment)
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
            await chats.session(conversationId)?.send(text, attachments: attachments)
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
