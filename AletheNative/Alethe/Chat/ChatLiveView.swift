import AletheChat
import AletheDesign
import AletheDocuments
import SwiftUI

struct ChatLiveView: View {
    let live: ChatLive
    let toolsSettled: Bool
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var open = false

    var body: some View {
        if let since = live.thinkingSince {
            VStack(alignment: .leading, spacing: metrics.size(6)) {
                Button { if live.thinking != nil { open.toggle() } } label: {
                    HStack(spacing: metrics.size(7)) {
                        AletheActivitySpinner(.fgMuted)
                        Text("chat.thinking").font(metrics.font(size: 12)).foregroundStyle(theme[.fgMuted])
                        ChatElapsed(since: since)
                            .font(metrics.monoFont(size: 10.5))
                            .foregroundStyle(theme[.fgFaint])
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if open, let thinking = live.thinking {
                    ChatClippedScroll(limit: 220) {
                        Text(verbatim: thinking)
                            .font(metrics.font(size: 12))
                            .lineSpacing(metrics.size(4))
                            .foregroundStyle(theme[.fgFaint])
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.leading, metrics.size(12))
                    .overlay(alignment: .leading) { theme[.borderSubtle].frame(width: metrics.size(2)) }
                }
            }
            .accessibilityIdentifier("chat.working")
        }
        if !live.draft.isEmpty {
            MarkdownBlocksView(blocks: MarkdownBlocks.parse(live.draft))
                .environment(\.markdownFind, nil)
                .environment(\.markdownChatStyle, true)
                .environment(\.markdownCaret, true)
        }
        if let retry = live.retry {
            HStack(spacing: metrics.size(8)) {
                AletheActivitySpinner(.statusWaiting)
                Text(verbatim: retry.max.map { format("chat.retrying", Int(retry.attempt), Int($0)) }
                    ?? String(localized: "chat.retryingOnce"))
                    .font(metrics.font(size: 12))
                    .foregroundStyle(theme[.statusWaiting])
            }
        }
        if live.draft.isEmpty, live.thinkingSince == nil, toolsSettled {
            ChatCaret().accessibilityLabel(Text("chat.responding")).accessibilityIdentifier("chat.working")
        }
    }
}

struct ChatCaret: View {
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let on = Int(context.date.timeIntervalSinceReferenceDate * 2).isMultiple(of: 2)
            theme[.fg]
                .frame(width: metrics.size(7), height: metrics.size(15))
                .opacity(on || metrics.reducesMotion ? 1 : 0)
        }
    }
}

struct ChatOffers: View {
    let blocks: [ChatBlock]
    @Environment(\.chatOrchestration) private var context

    var body: some View {
        if let context {
            ForEach(offers(context), id: \.toolID) { ChatOfferCard(offer: $0, context: context) }
        }
    }

    private func offers(_ context: ChatOrchestrationContext) -> [ChatOffer] {
        blocks.compactMap { block in
            guard case .tool(let tool) = block, ChatToolBlockView.isOffer(tool) else { return nil }
            return ChatOffer(tool: tool, in: context.conversation)
        }
    }
}

struct ChatSignInStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { ChatSignInBody(label: configuration.label) }
}

private struct ChatSignInBody<Content: View>: View {
    let label: Content
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: metrics.radius(.md))
        label
            .font(metrics.font(size: 12))
            .foregroundStyle(theme[.fg])
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, metrics.size(10))
            .frame(height: metrics.size(24))
            .background(theme[hovering ? .panelHover : .bgElevated], in: shape)
            .overlay(shape.strokeBorder(theme[.borderStrong], lineWidth: metrics.size(1)))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}
