import AletheDesign
import AppKit
import SwiftUI

struct ChatLightboxView: View {
    let image: ChatLightboxImage
    let onClose: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var actualSize = false
    @State private var file: NSImage?
    @State private var missing = false

    private var name: String {
        let name = image.alt.isEmpty ? image.url.lastPathComponent : image.alt
        return name.isEmpty ? String(localized: "chat.media.image") : name
    }

    var body: some View {
        VStack(spacing: 0) {
            bar
            stage
                .padding([.horizontal, .bottom], metrics.size(24))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { theme[.bg].opacity(0.92).contentShape(Rectangle()).onTapGesture(perform: onClose) }
        .task(id: image.url) { await load() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.lightbox")
    }

    private var bar: some View {
        HStack(spacing: metrics.size(4)) {
            Text(verbatim: name)
                .font(metrics.font(size: 12))
                .foregroundStyle(theme[.fgMuted])
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            button("arrow.up.right.square", "chat.media.openSource") { NSWorkspace.shared.open(image.url) }
                .accessibilityIdentifier("chat.media.openSource")
            button("xmark", "chat.media.close", action: onClose)
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("chat.media.close")
        }
        .padding(.horizontal, metrics.size(12))
        .frame(height: metrics.size(40))
    }

    private func button(_ symbol: String, _ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) { WebIcon(symbol).webProfileSized(15) }
            .buttonStyle(ChatIconButtonStyle())
            .help(Text(label))
            .accessibilityLabel(Text(label))
    }

    @ViewBuilder private var stage: some View {
        if actualSize {
            ScrollView([.horizontal, .vertical]) { picture }
                .webScrollStyle()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            picture.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder private var picture: some View {
        if let file {
            shown(Image(nsImage: file), size: file.size)
        } else if image.url.isFileURL {
            if missing {
                Text(verbatim: name).font(metrics.font(size: 12).italic()).foregroundStyle(theme[.fgFaint])
            }
        } else {
            AsyncImage(url: image.url) { phase in
                if let loaded = phase.image { shown(loaded, size: nil) } else { AletheActivitySpinner(.fgMuted) }
            }
        }
    }

    private func shown(_ picture: Image, size: CGSize?) -> some View {
        Group {
            if actualSize {
                picture
            } else {
                picture.resizable().scaledToFit()
                    .frame(maxWidth: size?.width, maxHeight: size?.height)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { actualSize.toggle() }
        .help(Text(actualSize ? LocalizedStringKey("chat.media.fit") : "chat.media.actualSize"))
        .accessibilityIdentifier("chat.media.zoom")
    }

    private func load() async {
        guard image.url.isFileURL else { return }
        let url = image.url
        let data = await Task.detached { try? Data(contentsOf: url) }.value
        file = data.flatMap { NSImage(data: $0) }
        missing = file == nil
    }
}
