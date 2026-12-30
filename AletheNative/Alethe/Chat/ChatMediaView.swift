import AletheChat
import AletheDesign
import AppKit
import SwiftUI

struct ChatLightboxImage: Identifiable, Hashable {
    let url: URL
    let alt: String

    var id: URL { url }
}

@MainActor @Observable
final class ChatLightbox {
    var image: ChatLightboxImage?
}

extension EnvironmentValues {
    @Entry var chatLightbox: ChatLightbox?
}

struct ChatImageView: View {
    let source: URL?
    let alt: String
    @Environment(\.chatFolder) private var folder
    @Environment(\.chatLightbox) private var lightbox
    @Environment(\.openURL) private var openURL
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var loadRemote = false
    @State private var local: NSImage?
    @State private var missing = false

    private var remote: Bool { source.map(ChatMedia.isRemote) ?? false }

    private var file: URL? {
        guard let source, !remote else { return nil }
        return URL(filePath: ChatMedia.localPath(source, cwd: folder))
    }

    var body: some View {
        Group {
            if let source, remote {
                remoteImage(source)
            } else if let local, let file {
                thumbnail(Image(nsImage: local).resizable(), width: local.size.width, url: file)
            } else {
                placeholder
            }
        }
        .task(id: file) { await load() }
    }

    @ViewBuilder
    private func remoteImage(_ source: URL) -> some View {
        if loadRemote {
            AsyncImage(url: source) { phase in
                if let image = phase.image {
                    thumbnail(image.resizable(), width: nil, url: source)
                } else if phase.error != nil {
                    Button(alt.isEmpty ? source.absoluteString : alt) { openURL(source) }
                        .buttonStyle(ChatButtonStyle(kind: .quiet))
                } else {
                    AletheActivitySpinner(.fgMuted)
                }
            }
        } else {
            Button { loadRemote = true } label: {
                HStack(spacing: metrics.size(8)) {
                    WebIcon("photo").webProfileSized(13)
                    Text(verbatim: alt.isEmpty ? (source.host() ?? source.absoluteString) : alt)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text("chat.media.loadImage").foregroundStyle(theme[.fg])
                }
                .font(metrics.font(size: 12))
                .foregroundStyle(theme[.fgMuted])
                .padding(.horizontal, metrics.size(10))
                .frame(height: metrics.size(30))
                .modifier(ChatCard(radius: metrics.radius(.md), fill: .bgSunken, dashed: true))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(Text(verbatim: source.absoluteString))
            .accessibilityIdentifier("chat.media.loadImage")
        }
    }

    private func thumbnail(_ image: Image, width: CGFloat?, url: URL) -> some View {
        Button { lightbox?.image = ChatLightboxImage(url: url, alt: alt) } label: {
            image.scaledToFit()
                .frame(maxWidth: width.map { min($0, metrics.size(420)) } ?? metrics.size(420),
                       maxHeight: metrics.size(320))
                .fixedSize(horizontal: false, vertical: true)
                .modifier(ChatCard(radius: metrics.radius(.md), fill: .bgSunken))
        }
        .buttonStyle(.plain)
        .help(Text("chat.media.enlarge"))
        .accessibilityLabel(alt.isEmpty ? Text("chat.media.enlarge") : Text(verbatim: alt))
        .accessibilityIdentifier("chat.media.image")
    }

    private var placeholder: some View {
        Text(verbatim: missing ? (alt.isEmpty ? (source?.lastPathComponent ?? "") : alt) : "")
            .font(metrics.font(size: 12).italic())
            .foregroundStyle(theme[.fgFaint])
    }

    private func load() async {
        guard let file else { return }
        let data = await Task.detached { try? Data(contentsOf: file) }.value
        local = data.flatMap { NSImage(data: $0) }
        missing = local == nil
    }
}
