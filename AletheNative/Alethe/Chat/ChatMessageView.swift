import AletheChat
import AletheDesign
import AletheDocuments
import SwiftUI

struct ChatMessageView: View {
    let message: ChatMessage
    let live: ChatLive?

    var body: some View {
        if case .user(let prompt) = message, let shell = prompt.shell {
            ChatShellMessageView(message: prompt, shell: shell, running: live?.busy == true)
        } else if case .user(let prompt) = message {
            ChatUserBubble(message: prompt)
        } else if case .assistant(let reply) = message {
            ChatAssistantView(reply: reply, live: reply.endedAt == nil ? live : nil)
        }
    }
}

struct ChatUserBubble: View {
    let message: ChatUserMessage
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        VStack(alignment: .trailing, spacing: metrics.space(.xs)) {
            MarkedText(AttributedString.linked(message.text))
                .font(metrics.font(.body))
                .foregroundStyle(theme[.textPrimary])
                .textSelection(.enabled)
                .padding(.horizontal, metrics.space(.l))
                .padding(.vertical, metrics.space(.m))
                .background(theme[.panel], in: RoundedRectangle(cornerRadius: metrics.radius(.lg)))
            ForEach(message.attachments ?? [], id: \.path) { attachment in
                Label(attachment.name, systemImage: attachment.image ? "photo" : "doc")
                    .font(metrics.font(.caption))
                    .foregroundStyle(theme[.textTertiary])
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

struct ChatAssistantView: View {
    let reply: ChatAssistantMessage
    let live: ChatLive?
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        let fold = ChatOrchestration.fold(reply.blocks)
        VStack(alignment: .leading, spacing: metrics.space(.m)) {
            ForEach(Array(reply.blocks.enumerated()), id: \.offset) { _, block in
                if !fold.hides(block) { ChatBlockView(block: block) }
            }
            if let live {
                ChatLiveView(live: live)
            }
            if let error = reply.error {
                Label { Text(verbatim: error) } icon: { Image(systemName: "exclamationmark.triangle") }
                    .font(metrics.font(.footnote))
                    .foregroundStyle(theme[.statusStopped])
                    .textSelection(.enabled)
            } else if reply.interrupted == true {
                Text("chat.stopped")
                    .font(metrics.font(.footnote))
                    .foregroundStyle(theme[.textTertiary])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.chatOrchestrationFold, fold)
    }
}

struct ChatLiveView: View {
    let live: ChatLive
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        if !live.draft.isEmpty {
            MarkdownBlocksView(blocks: MarkdownBlocks.parse(live.draft))
                .textSelection(.enabled)
                .environment(\.markdownFind, nil)
        } else if live.busy {
            HStack(spacing: metrics.space(.s)) {
                ProgressView().controlSize(.small)
                Text(live.thinkingSince == nil ? "chat.responding" : "chat.thinking")
                    .font(metrics.font(.footnote))
                    .foregroundStyle(theme[.textTertiary])
            }
            .accessibilityIdentifier("chat.working")
        }
    }
}
