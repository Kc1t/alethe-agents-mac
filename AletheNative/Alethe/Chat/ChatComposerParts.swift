import AletheChat
import AletheDesign
import SwiftUI

struct ChatMentionList: View {
    let files: [String]
    let onPick: (String) -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(files, id: \.self) { file in
                Button { onPick(file) } label: {
                    Text(verbatim: file)
                        .font(metrics.font(.footnote).monospaced())
                        .foregroundStyle(theme[.textPrimary])
                        .lineLimit(1)
                        .truncationMode(.head)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, metrics.space(.xxs))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(metrics.space(.s))
        .background(theme[.bgElevated], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
        .accessibilityIdentifier("chat.mentions")
    }
}

struct ChatAttachmentChips: View {
    let attachments: [ChatAttachment]
    let onRemove: (ChatAttachment) -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: metrics.space(.s)) {
                ForEach(attachments, id: \.path) { attachment in
                    HStack(spacing: metrics.space(.xs)) {
                        Image(systemName: attachment.image ? "photo" : "doc")
                        Text(verbatim: attachment.name).lineLimit(1)
                        Text(verbatim: ChatAttachments.formatSize(attachment.size))
                            .foregroundStyle(theme[.textTertiary])
                        Button { onRemove(attachment) } label: { Image(systemName: "xmark") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(Text("chat.attach.remove"))
                    }
                    .font(metrics.font(.caption))
                    .padding(.horizontal, metrics.space(.s))
                    .padding(.vertical, metrics.space(.xxs))
                    .background(theme[.panel], in: Capsule())
                }
            }
        }
        .scrollIndicators(.never)
    }
}
