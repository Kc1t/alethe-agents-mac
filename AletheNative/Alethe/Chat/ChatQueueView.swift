import AletheChat
import AletheDesign
import SwiftUI

struct ChatQueueView: View {
    let conversationId: String
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    private var chats: ChatPaneSessions { environment.contentPanes.chats }
    private var snapshot: ChatSessionSnapshot? { chats.snapshots[conversationId] }

    var body: some View {
        if let snapshot, !snapshot.queued.isEmpty {
            VStack(alignment: .leading, spacing: metrics.space(.xxs)) {
                Text(verbatim: String(format: String(localized: "chat.queue.title"), snapshot.queued.count))
                    .font(metrics.font(.caption).weight(.semibold))
                    .foregroundStyle(theme[.textSecondary])
                ForEach(snapshot.queued, id: \.id) { item in
                    row(item, sending: snapshot.steering.contains(item.id), busy: snapshot.live.busy,
                        canSend: ChatQueue.canSendNow(item.text, in: snapshot))
                }
            }
            .padding(.horizontal, metrics.space(.m))
            .padding(.top, metrics.space(.s))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("chat.queue")
        }
    }

    private func row(_ item: ChatQueuedMessage, sending: Bool, busy: Bool, canSend: Bool) -> some View {
        HStack(spacing: metrics.space(.s)) {
            Text(verbatim: item.text)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(Text(verbatim: item.text))
            if !item.attachments.isEmpty {
                Label { Text(verbatim: String(item.attachments.count)) } icon: { Image(systemName: "paperclip") }
                    .foregroundStyle(theme[.textTertiary])
            }
            if sending {
                Text("chat.queue.sending").foregroundStyle(theme[.textTertiary])
            } else {
                actions(item, busy: busy, canSend: canSend)
            }
        }
        .font(metrics.font(.caption))
        .padding(.horizontal, metrics.space(.s))
        .padding(.vertical, metrics.space(.xxs))
        .background(theme[.panel], in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
    }

    @ViewBuilder
    private func actions(_ item: ChatQueuedMessage, busy: Bool, canSend: Bool) -> some View {
        if canSend {
            Button("chat.queue.sendNow") { run { await $0.sendQueuedNow(item.id) } }
                .buttonStyle(.borderless)
                .help(busy ? Text("chat.queue.sendNowHint") : Text("chat.queue.sendNow"))
        }
        Button { run { await $0.unqueue(item.id) } } label: { Image(systemName: "xmark") }
            .buttonStyle(.borderless)
            .help(Text("chat.queue.remove"))
            .accessibilityLabel(Text("chat.queue.remove"))
    }

    private func run(_ action: @escaping @Sendable (ChatSession) async -> Void) {
        guard let session = chats.session(conversationId) else { return }
        Task { await action(session) }
    }
}
