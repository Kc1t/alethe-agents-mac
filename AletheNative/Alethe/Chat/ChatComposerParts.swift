import AletheChat
import AletheDesign
import SwiftUI

struct ChatPopupRow: View {
    let title: String
    var hint = ""
    let detail: String
    let marked: Bool
    let onHover: () -> Void
    let action: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: metrics.size(10)) {
                HStack(spacing: metrics.size(5)) {
                    Text(verbatim: title).font(metrics.monoFont(size: 12)).foregroundStyle(theme[.fg])
                    if !hint.isEmpty {
                        Text(verbatim: hint).font(metrics.monoFont(size: 11)).foregroundStyle(theme[.fgFaint])
                    }
                }
                .fixedSize()
                Text(verbatim: detail)
                    .font(metrics.font(size: 11.5))
                    .foregroundStyle(theme[.fgFaint])
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .lineLimit(1)
            .padding(.horizontal, metrics.size(8))
            .padding(.vertical, metrics.size(6))
            .background(theme[.panelHover].opacity(marked ? 1 : 0),
                        in: RoundedRectangle(cornerRadius: metrics.size(7)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { if $0 { onHover() } }
    }
}

struct ChatPopupList<Content: View>: View {
    let count: Int
    let selected: Int
    @ViewBuilder let content: () -> Content
    @Environment(\.metrics) private var metrics

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0, content: content)
            }
            .webScrollStyle()
            .frame(height: metrics.size(min(CGFloat(max(count, 1)) * 26, 288)))
            .onChange(of: selected) { proxy.scrollTo(selected) }
        }
        .modifier(ChatPopup())
    }
}

struct ChatMentionList: View {
    let files: [String]
    let selected: Int
    let onSelect: (Int) -> Void
    let onPick: (String) -> Void

    var body: some View {
        ChatPopupList(count: files.count, selected: selected) {
            ForEach(Array(files.enumerated()), id: \.offset) { index, file in
                let url = URL(filePath: file)
                ChatPopupRow(title: url.lastPathComponent,
                             detail: file.contains("/") ? url.deletingLastPathComponent().relativePath : "",
                             marked: index == selected, onHover: { onSelect(index) }, action: { onPick(file) })
                    .id(index)
            }
        }
        .accessibilityIdentifier("chat.mentions")
    }
}

struct ChatAttachmentChips: View {
    let attachments: [ChatAttachment]
    let onRemove: (ChatAttachment) -> Void
    @Environment(\.metrics) private var metrics

    var body: some View {
        FlowLayout(spacing: metrics.size(8), lineSpacing: metrics.size(8), leading: true) {
            ForEach(attachments, id: \.path) { attachment in
                ChatAttachmentChip(attachment: attachment) { onRemove(attachment) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ChatAttachmentChip: View {
    let attachment: ChatAttachment
    var onRemove: (() -> Void)?
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatLightbox) private var lightbox
    @State private var preview: NSImage?

    var body: some View {
        Group {
            if let preview {
                Button(action: enlarge) {
                    Image(nsImage: preview).resizable().scaledToFill()
                        .frame(width: metrics.size(onRemove == nil ? 120 : 64),
                               height: metrics.size(onRemove == nil ? 84 : 64))
                        .clipped()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                file
            }
        }
        .modifier(ChatCard(radius: metrics.radius(.md), fill: .bgSunken))
        .overlay(alignment: .topTrailing) {
            if let onRemove {
                Button(action: onRemove) { WebIcon("xmark").webProfileSized(10) }
                    .buttonStyle(ChatIconButtonStyle(width: 18, height: 18, radius: 9))
                    .background(theme[.bgElevated], in: Circle())
                    .overlay(Circle().strokeBorder(theme[.borderSubtle], lineWidth: metrics.size(1)))
                    .padding(metrics.size(3))
                    .accessibilityLabel(Text("chat.attach.remove"))
            }
        }
        .help(Text(verbatim: attachment.path))
        .task(id: attachment.path) { await load() }
    }

    private func enlarge() {
        lightbox?.image = ChatLightboxImage(url: URL(filePath: attachment.path), alt: attachment.name)
    }

    private var file: some View {
        HStack(spacing: metrics.size(9)) {
            WebIcon("doc.text").webProfileSized(14)
                .foregroundStyle(theme[.fgMuted])
                .frame(width: metrics.size(28), height: metrics.size(32))
                .background(theme[.panel], in: RoundedRectangle(cornerRadius: metrics.size(5)))
            VStack(alignment: .leading, spacing: metrics.size(1)) {
                Text(verbatim: attachment.name)
                    .font(metrics.font(size: 12))
                    .foregroundStyle(theme[.fg])
                Text(verbatim: ChatAttachments.formatSize(attachment.size))
                    .font(metrics.monoFont(size: 10.5))
                    .foregroundStyle(theme[.fgFaint])
            }
            .lineLimit(1)
            .truncationMode(.middle)
        }
        .padding(.leading, metrics.size(8))
        .padding(.trailing, metrics.size(28))
        .frame(height: metrics.size(48))
        .frame(maxWidth: metrics.size(220))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func load() async {
        guard attachment.image else { return }
        let path = attachment.path
        let data = await Task.detached { try? Data(contentsOf: URL(filePath: path)) }.value
        preview = data.flatMap { NSImage(data: $0) }
    }
}

struct ChatPopupNote: View {
    let text: LocalizedStringKey
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        Text(text)
            .font(metrics.font(size: 12))
            .foregroundStyle(theme[.fgFaint])
            .padding(metrics.size(8))
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(ChatPopup())
    }
}
