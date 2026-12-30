import AletheChat
import AletheDesign
import AppKit
import SwiftUI
import WebKit

struct ChatVideoEmbeds: View {
    let text: String
    @Environment(\.metrics) private var metrics

    var body: some View {
        let videos = ChatVideo.videos(in: text)
        if !videos.isEmpty {
            VStack(alignment: .leading, spacing: metrics.size(8)) {
                ForEach(videos) { ChatVideoCard(video: $0) }
            }
            .padding(.top, metrics.size(8))
        }
    }
}

private struct ChatVideoCard: View {
    let video: ChatVideo
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var playing = false
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay { if playing { WebEmbedPlayer(url: video.embed) } else { cover } }
                .clipped()
            bar
        }
        .modifier(ChatCard(radius: metrics.radius(.md), fill: .bgSunken))
        .frame(maxWidth: metrics.size(480))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.video")
    }

    private var cover: some View {
        let label = Text(verbatim: format("chat.media.play", video.provider))
        return Button { playing = true } label: {
            ZStack {
                if let thumbnail = video.thumbnail {
                    AsyncImage(url: thumbnail) { phase in
                        if let image = phase.image { image.resizable().scaledToFill() }
                    }
                }
                WebIcon("play").webProfileSized(18)
                    .foregroundStyle(theme[hovering ? .bg : .fg])
                    .frame(width: metrics.size(48), height: metrics.size(48))
                    .background(theme[hovering ? .fg : .bg].opacity(hovering ? 1 : 0.78), in: Circle())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(label)
        .accessibilityLabel(label)
    }

    private var bar: some View {
        HStack(spacing: metrics.size(6)) {
            Text(verbatim: video.provider)
                .font(metrics.font(size: 11, weight: .semibold))
                .foregroundStyle(theme[.fgMuted])
            Text(verbatim: video.url.absoluteString)
                .font(metrics.font(size: 11))
                .foregroundStyle(theme[.fgFaint])
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            if playing { button("xmark", "chat.media.stop", size: 12) { playing = false } }
            button("arrow.up.right.square", "chat.media.openInBrowser", size: 12) {
                NSWorkspace.shared.open(video.url)
            }
        }
        .padding(.leading, metrics.size(10))
        .padding(.trailing, metrics.size(4))
        .frame(height: metrics.size(28))
    }

    private func button(_ symbol: String, _ label: LocalizedStringKey, size: CGFloat,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) { WebIcon(symbol).webProfileSized(size) }
            .buttonStyle(ChatIconButtonStyle(width: 22, height: 22, radius: 5))
            .help(Text(label))
            .accessibilityLabel(Text(label))
    }
}
