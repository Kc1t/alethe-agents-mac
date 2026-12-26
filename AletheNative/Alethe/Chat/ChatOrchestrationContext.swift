import AletheChat
import AletheModel
import SwiftUI

struct ChatOrchestrationContext {
    var conversation: ChatConversation
    var busy: Bool
    var send: @MainActor (String) -> Void
    var openBeside: @MainActor (ChatOffer) async -> Bool
    var keepHere: @MainActor (ChatOffer) async -> Bool
    var reveal: @MainActor (String) -> Void
    var showBoard: @MainActor () -> Void
}

extension EnvironmentValues {
    @Entry var chatOrchestration: ChatOrchestrationContext? = nil
    @Entry var chatOrchestrationFold = ChatOrchestrationFold()
}

struct ChatToolBlockView: View {
    let tool: ChatToolBlock
    @Environment(\.chatOrchestration) private var context
    @Environment(\.chatOrchestrationFold) private var fold

    var body: some View {
        if let context, ChatOrchestration.action(tool.name) == ChatOrchestration.delegate {
            ChatOrchestrationCard(tool: tool, checks: fold.checks[tool.id] ?? 0, context: context)
        } else if let context, let offer = ChatOffer(tool: tool, in: context.conversation) {
            ChatOfferCard(offer: offer, context: context)
        } else {
            ChatToolStepView(tool: tool)
        }
    }
}
