import AletheChat
import AletheDesign
import AletheModel
import SwiftUI

struct ChatPaneView: View {
    let conversationId: String
    let project: Project
    let isFocused: Bool
    let onClose: () -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @State private var agent = ChatAgent.claude
    @State private var fullAccess = false

    private var chats: ChatPaneSessions { environment.contentPanes.chats }
    private var snapshot: ChatSessionSnapshot? { chats.snapshots[conversationId] }

    var body: some View {
        VStack(spacing: 0) {
            ChatPaneHeader(snapshot: snapshot, isFocused: isFocused, onStop: interrupt, onClose: onClose)
            Divider()
            if let snapshot {
                ChatThreadView(snapshot: snapshot)
            } else {
                ChatStartView(agent: $agent, fullAccess: $fullAccess)
            }
            ChatComposerView(draftKey: "grid:\(conversationId)", folder: project.folder,
                             state: ChatComposerState(busy: snapshot?.live.busy ?? false, error: snapshot?.error),
                             onSend: send, onStop: interrupt)
        }
        .background(theme[.bgSunken])
        .task(id: conversationId) { await chats.attach(conversationId, environment: environment) }
        .onDisappear { chats.hide(conversationId) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pane.chat")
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

    private func interrupt() {
        guard let session = chats.session(conversationId) else { return }
        Task { await session.interrupt() }
    }
}
