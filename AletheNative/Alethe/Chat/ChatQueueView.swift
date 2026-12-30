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
            VStack(alignment: .leading, spacing: metrics.size(4)) {
                Text(verbatim: String(format: String(localized: "chat.queue.title"), snapshot.queued.count))
                    .font(metrics.font(size: 10.5, weight: .semibold))
                    .textCase(.uppercase)
                    .tracking(metrics.size(0.6))
                    .foregroundStyle(theme[.fgFaint])
                ForEach(snapshot.queued, id: \.id) { item in
                    row(item, sending: snapshot.steering.contains(item.id), busy: snapshot.live.busy,
                        canSend: ChatQueue.canSendNow(item.text, in: snapshot))
                }
            }
            .padding(.horizontal, metrics.size(10))
            .padding(.top, metrics.size(8))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("chat.queue")
        }
    }

    private func row(_ item: ChatQueuedMessage, sending: Bool, busy: Bool, canSend: Bool) -> some View {
        HStack(spacing: metrics.size(8)) {
            Text(verbatim: item.text)
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(theme[.fg])
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(Text(verbatim: item.text))
            if !item.attachments.isEmpty {
                HStack(spacing: metrics.size(3)) {
                    WebIcon("paperclip").webProfileSized(11)
                    Text(verbatim: String(item.attachments.count)).font(metrics.monoFont(size: 10.5))
                }
                .foregroundStyle(theme[.fgFaint])
            }
            if sending {
                Text("chat.queue.sending").foregroundStyle(theme[.fgFaint])
            } else {
                actions(item, busy: busy, canSend: canSend)
            }
        }
        .font(metrics.font(size: 12))
        .padding(.horizontal, metrics.size(8))
        .padding(.vertical, metrics.size(5))
        .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
        .overlay(RoundedRectangle(cornerRadius: metrics.radius(.md))
            .strokeBorder(theme[.border], style: StrokeStyle(lineWidth: metrics.size(1), dash: [3, 3])))
    }

    @ViewBuilder
    private func actions(_ item: ChatQueuedMessage, busy: Bool, canSend: Bool) -> some View {
        if canSend {
            Button("chat.queue.sendNow") { run { await $0.sendQueuedNow(item.id) } }
                .buttonStyle(ChatButtonStyle(kind: .quiet, fontSize: 11.5))
                .help(busy ? Text("chat.queue.sendNowHint") : Text("chat.queue.sendNow"))
        }
        Button { run { await $0.unqueue(item.id) } } label: { WebIcon("xmark").webProfileSized(12) }
            .buttonStyle(ChatIconButtonStyle(width: 20, height: 20, radius: 4))
            .help(Text("chat.queue.remove"))
            .accessibilityLabel(Text("chat.queue.remove"))
    }

    private func run(_ action: @escaping @Sendable (ChatSession) async -> Void) {
        guard let session = chats.session(conversationId) else { return }
        Task { await action(session) }
    }
}
