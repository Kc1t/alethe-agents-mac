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
    @Entry var chatLightbox: ChatLightbox? = nil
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
                        .buttonStyle(.link)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
        } else {
            Button { loadRemote = true } label: {
                HStack(spacing: metrics.space(.s)) {
                    Image(systemName: "photo")
                    Text(verbatim: alt.isEmpty ? (source.host() ?? source.absoluteString) : alt)
                        .lineLimit(1)
                        .foregroundStyle(theme[.textSecondary])
                    Text("chat.media.loadImage")
                        .foregroundStyle(theme[.accent])
                }
                .font(metrics.font(.footnote))
                .padding(.horizontal, metrics.space(.m))
                .padding(.vertical, metrics.space(.s))
                .background(theme[.panel], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
            }
            .buttonStyle(.plain)
            .help(Text(verbatim: source.absoluteString))
            .accessibilityIdentifier("chat.media.loadImage")
        }
    }

    private func thumbnail(_ image: Image, width: CGFloat?, url: URL) -> some View {
        Button { lightbox?.image = ChatLightboxImage(url: url, alt: alt) } label: {
            image.scaledToFit()
                .frame(maxWidth: width.map { min($0, metrics.size(560)) } ?? metrics.size(560),
                       maxHeight: metrics.size(320))
                .clipShape(RoundedRectangle(cornerRadius: metrics.radius(.md)))
        }
        .buttonStyle(.plain)
        .help(Text("chat.media.enlarge"))
        .accessibilityLabel(alt.isEmpty ? Text("chat.media.enlarge") : Text(verbatim: alt))
        .accessibilityIdentifier("chat.media.image")
    }

    private var placeholder: some View {
        Label { Text(verbatim: alt.isEmpty ? (source?.lastPathComponent ?? "") : alt) } icon: {
            Image(systemName: missing ? "photo.badge.exclamationmark" : "photo")
        }
        .font(metrics.font(.footnote))
        .foregroundStyle(theme[.textTertiary])
    }

    private func load() async {
        guard let file else { return }
        let data = await Task.detached { try? Data(contentsOf: file) }.value
        local = data.flatMap { NSImage(data: $0) }
        missing = local == nil
    }
}

struct ChatLightboxView: View {
    let image: ChatLightboxImage
    let onClose: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var actualSize = false
    @State private var file: NSImage?
    @State private var missing = false

    private var name: String {
        image.alt.isEmpty ? image.url.lastPathComponent : image.alt
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: metrics.space(.s)) {
                Text(verbatim: name.isEmpty ? String(localized: "chat.media.image") : name)
                    .font(metrics.font(.footnote).weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(Text(verbatim: image.url.isFileURL ? image.url.path(percentEncoded: false)
                        : image.url.absoluteString))
                Spacer(minLength: 0)
                Button(actualSize ? LocalizedStringKey("chat.media.fit") : "chat.media.actualSize") {
                    actualSize.toggle()
                }
                    .accessibilityIdentifier("chat.media.zoom")
                Button("chat.media.openSource") { NSWorkspace.shared.open(image.url) }
                    .accessibilityIdentifier("chat.media.openSource")
                Button("chat.media.close", action: onClose)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("chat.media.close")
            }
            .padding(metrics.space(.m))
            Divider()
            ScrollView([.horizontal, .vertical]) {
                picture
                    .onTapGesture { actualSize.toggle() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme[.bgSunken])
        }
        .frame(minWidth: metrics.size(480), idealWidth: metrics.size(960), minHeight: metrics.size(360),
               idealHeight: metrics.size(720))
        .background(theme[.bg])
        .task(id: image.url) { await load() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.lightbox")
    }

    @ViewBuilder
    private var picture: some View {
        if let file {
            shown(Image(nsImage: file))
        } else if image.url.isFileURL {
            Image(systemName: missing ? "photo.badge.exclamationmark" : "photo")
                .foregroundStyle(theme[.textTertiary])
                .padding(metrics.space(.huge))
        } else {
            AsyncImage(url: image.url) { phase in
                if let loaded = phase.image { shown(loaded) } else { ProgressView() }
            }
        }
    }

    private func load() async {
        guard image.url.isFileURL else { return }
        let url = image.url
        let data = await Task.detached { try? Data(contentsOf: url) }.value
        file = data.flatMap { NSImage(data: $0) }
        missing = file == nil
    }

    @ViewBuilder
    private func shown(_ picture: Image) -> some View {
        if actualSize {
            picture
        } else {
            picture.resizable().scaledToFit()
                .frame(maxWidth: metrics.size(960), maxHeight: metrics.size(660))
        }
    }
}
