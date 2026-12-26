import AletheChat
import AletheModel
import Foundation

@MainActor
enum ChatOrchestrationActions {
    static func context(_ snapshot: ChatSessionSnapshot, project: Project, environment: AppEnvironment,
                        send: @escaping @MainActor (String) -> Void) -> ChatOrchestrationContext {
        let conversation = snapshot.conversation
        let chats = environment.contentPanes.chats
        return ChatOrchestrationContext(
            conversation: conversation,
            busy: snapshot.live.busy,
            send: send,
            openBeside: { offer in
                Task {
                    let opened = await chats.spinOff(offer, from: conversation, environment: environment)
                    guard let id = opened else { return }
                    show(.chat(conversationId: id), in: project, environment: environment)
                }
            },
            keepHere: { offer in
                Task { await chats.session(conversation.id)?.recordOffer(offer.toolID, chat: nil) }
            },
            reveal: { show(.chat(conversationId: $0), in: project, environment: environment) },
            showBoard: { show(.orchestrator, in: project, environment: environment) }
        )
    }

    static func show(_ content: PaneContent, in project: Project, environment: AppEnvironment) {
        guard let workspace = environment.workspace else { return }
        let current = workspace.document.project(project.id) ?? project
        if let pane = current.panes.first(where: { $0.content == content }) {
            workspace.update {
                $0.workspace.focusedPaneID = pane.id
                $0.workspace.selectedProjectID = project.id
            }
            return
        }
        workspace.update { _ = $0.addPane(to: project.id, content: content) }
    }
}
