import AletheChat
import AletheDesign
import SwiftUI

struct ChatToolStepView: View {
    private static let resultLineLimit = 40

    let tool: ChatToolBlock
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatFolder) private var folder
    @State private var open = false

    private var running: Bool { tool.endedAt == nil }

    var body: some View {
        disclosure
        if let image = ChatMedia.toolImage(tool) {
            ChatImageView(source: URL(filePath: ChatMedia.localPath(image, cwd: folder)),
                          alt: ChatMedia.relativePath(image, cwd: folder))
        }
    }

    private var disclosure: some View {
        DisclosureGroup(isExpanded: $open) {
            VStack(alignment: .leading, spacing: metrics.space(.s)) {
                ForEach(Array((tool.children ?? []).enumerated()), id: \.offset) { _, child in
                    ChatBlockView(block: child)
                }
                ForEach(tool.diffs ?? [], id: \.path) { diff in
                    ChatDiffView(diff: diff)
                }
                if let result = tool.result, !result.isEmpty {
                    Text(verbatim: Self.clipped(result))
                        .font(metrics.font(.caption).monospaced())
                        .foregroundStyle(theme[.textSecondary])
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.leading, metrics.space(.m))
            .environment(\.markdownFind, nil)
        } label: {
            label
        }
    }

    private var label: some View {
        HStack(spacing: metrics.space(.s)) {
            if running {
                ProgressView().controlSize(.mini)
            } else {
                Image(systemName: ChatToolSummary.failed(tool) ? "xmark.circle" : "checkmark.circle")
                    .foregroundStyle(theme[ChatToolSummary.failed(tool) ? .statusStopped : .textTertiary])
            }
            Text(verbatim: tool.name)
                .font(metrics.font(.footnote).weight(.medium))
                .foregroundStyle(theme[.textPrimary])
            Text(verbatim: ChatToolSummary.detail(tool))
                .font(metrics.font(.footnote).monospaced())
                .foregroundStyle(theme[.textTertiary])
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .accessibilityElement(children: .combine)
    }

    private static func clipped(_ text: String) -> String {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.count > resultLineLimit else { return text }
        return lines.prefix(resultLineLimit).joined(separator: "\n") + "\n…"
    }
}

struct ChatDiffView: View {
    let diff: ChatFileDiff
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: diff.path)
                .font(metrics.font(.caption).weight(.medium))
                .foregroundStyle(theme[.textSecondary])
                .padding(.bottom, metrics.space(.xs))
            ForEach(Array(diff.hunks.enumerated()), id: \.offset) { _, hunk in
                ForEach(Array(hunk.lines.enumerated()), id: \.offset) { _, line in
                    Text(verbatim: line)
                        .font(metrics.font(.caption).monospaced())
                        .foregroundStyle(theme[.textPrimary])
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Self.background(line, theme: theme))
                }
            }
        }
        .textSelection(.enabled)
    }

    private static func background(_ line: String, theme: Theme) -> Color {
        if line.hasPrefix("+") { return theme[.statusWorkingSoft] }
        if line.hasPrefix("-") { return theme[.statusOfflineSoft] }
        return .clear
    }
}
