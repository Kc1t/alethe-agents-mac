import AletheChat
import AletheDesign
import SwiftUI

struct ChatThreadView: View {
    let snapshot: ChatSessionSnapshot
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: metrics.space(.m)) {
                ForEach(snapshot.conversation.messages) { message in
                    Text(verbatim: Self.text(of: message))
                        .font(metrics.font(.body))
                        .foregroundStyle(theme[message.role == "user" ? .textPrimary : .textSecondary])
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: message.role == "user" ? .trailing : .leading)
                }
            }
            .padding(metrics.space(.l))
        }
        .defaultScrollAnchor(.bottom)
    }

    static func text(of message: ChatMessage) -> String {
        if case .user(let user) = message { return user.text }
        guard case .assistant(let reply) = message else { return "" }
        let parts = reply.blocks.compactMap { block -> String? in
            guard case .text(let text) = block else { return nil }
            return text.text
        }
        return parts.joined(separator: "\n\n")
    }
}
