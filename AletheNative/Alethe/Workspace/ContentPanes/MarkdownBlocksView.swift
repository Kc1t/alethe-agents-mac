import AletheDesign
import AletheDocuments
import AppKit
import SwiftUI

struct MarkdownBlocksView: View {
    let blocks: [MarkdownBlock]
    @Environment(\.metrics) private var metrics
    @Environment(\.markdownChatStyle) private var chatStyle
    @Environment(\.markdownCaret) private var caret

    var body: some View {
        VStack(alignment: .leading, spacing: chatStyle ? metrics.size(10) : metrics.space(.l)) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                let last = caret && index == blocks.count - 1
                MarkdownBlockView(block: block).environment(\.markdownCaret, last && Self.holdsCaret(block))
                if last, !Self.holdsCaret(block) { ChatCaret() }
            }
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func holdsCaret(_ block: MarkdownBlock) -> Bool {
        if case .heading = block { return true }
        if case .paragraph = block { return true }
        if case .list = block { return true }
        if case .quote = block { return true }
        return false
    }
}

private struct MarkdownBlockView: View {
    let block: MarkdownBlock
    @Environment(\.markdownCaret) private var caret
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.markdownChatImages) private var chatImages
    @Environment(\.markdownChatStyle) private var chatStyle

    var body: some View {
        if case .heading(let level, let text) = block {
            VStack(alignment: .leading, spacing: metrics.space(.xs)) {
                MarkedText(text)
                    .font(headingFont(level))
                    .foregroundStyle(theme[.textPrimary])
                if level <= 2, !chatStyle { Rectangle().fill(theme[.borderSubtle]).frame(height: metrics.size(1)) }
            }
            .padding(.top, level <= 2 ? metrics.space(.s) : 0)
            .accessibilityAddTraits(.isHeader)
        } else if case .paragraph(let text) = block {
            MarkedText(text)
                .font(metrics.isWebInterface ? metrics.font(size: 14) : metrics.font(.body))
                .foregroundStyle(theme[.textPrimary])
                .lineSpacing(metrics.isWebInterface ? metrics.size(9.1) : metrics.space(.xxs))
                .fixedSize(horizontal: false, vertical: true)
        } else if case .image(let source, let alt) = block, chatImages {
            ChatImageView(source: source, alt: alt)
        } else if case .image(let source, let alt) = block {
            MarkdownImage(source: source, alt: alt)
        } else if case .code(let language, let code) = block, chatStyle {
            ChatCodeBlock(language: language, code: code)
        } else if case .code(_, let code) = block {
            ScrollView(.horizontal) {
                MarkedText(AttributedString(code))
                    .font(metrics.font(.body).monospaced())
                    .foregroundStyle(theme[.textPrimary])
                    .padding(metrics.space(.m))
            }
            .webScrollStyle()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
            .overlay(RoundedRectangle(cornerRadius: metrics.radius(.md)).strokeBorder(theme[.borderSubtle]))
        } else if case .html(let html) = block {
            MarkedText(AttributedString(html))
                .font(metrics.font(.body).monospaced())
                .foregroundStyle(theme[.textSecondary])
        } else if case .quote(let blocks) = block {
            HStack(alignment: .top, spacing: metrics.space(.m)) {
                Rectangle().fill(theme[.borderStrong]).frame(width: metrics.size(3))
                MarkdownBlocksView(blocks: blocks)
                    .foregroundStyle(theme[.textSecondary])
            }
            .fixedSize(horizontal: false, vertical: true)
        } else if case .list(let ordered, let start, let items) = block {
            VStack(alignment: .leading, spacing: chatStyle ? metrics.size(6) : metrics.space(.xs)) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .firstTextBaseline, spacing: metrics.space(.s)) {
                        marker(ordered: ordered, number: start + index, checkbox: item.checkbox)
                        MarkdownBlocksView(blocks: item.blocks)
                            .environment(\.markdownCaret, caret && index == items.count - 1)
                    }
                }
            }
        } else if case .table(let header, let alignments, let rows) = block {
            ScrollView(.horizontal) {
                Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                    GridRow {
                        ForEach(Array(header.enumerated()), id: \.offset) { column, cell in
                            tableCell(cell, alignment: alignments[column], header: true)
                        }
                    }
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        GridRow {
                            ForEach(Array(row.enumerated()), id: \.offset) { column, cell in
                                tableCell(cell, alignment: alignments[column], header: false)
                            }
                        }
                    }
                }
                .overlay(Rectangle().strokeBorder(theme[.border]))
            }
            .webScrollStyle()
        } else if case .rule = block {
            Rectangle().fill(theme[.border]).frame(height: metrics.size(1))
        }
    }

    private func headingFont(_ level: Int) -> Font {
        if chatStyle { return metrics.font(size: 14.5, weight: .semibold) }
        if metrics.isWebInterface {
            let multiplier: CGFloat = level == 1 ? 1.7 : level == 2 ? 1.4 : level == 3 ? 1.18 : 1
            return metrics.font(size: 14 * multiplier, weight: .semibold)
        }
        return if case 1 = level {
            metrics.font(.title1)
        } else if case 2 = level {
            metrics.font(.title2)
        } else if case 3 = level {
            metrics.font(.title3)
        } else {
            metrics.font(.headline)
        }
    }

    @ViewBuilder
    private func marker(ordered: Bool, number: Int, checkbox: Bool?) -> some View {
        if let checkbox {
            Image(systemName: checkbox ? "checkmark.square.fill" : "square")
                .foregroundStyle(theme[checkbox ? .accent : .textTertiary])
                .accessibilityLabel(Text(checkbox ? LocalizedStringKey("markdown.task.done") : "markdown.task.open"))
        } else if ordered {
            Text(verbatim: "\(number).")
                .font(metrics.font(.body).monospacedDigit())
                .foregroundStyle(theme[.textSecondary])
        } else if chatStyle {
            Text(verbatim: "•")
                .font(metrics.font(size: 14))
                .hidden()
                .overlay {
                    Circle().fill(theme[.fg]).frame(width: metrics.size(5.5), height: metrics.size(5.5))
                }
                .accessibilityHidden(true)
        } else {
            Text(verbatim: "•").foregroundStyle(theme[.textSecondary])
        }
    }

    private func tableCell(_ text: AttributedString, alignment: MarkdownColumnAlignment, header: Bool) -> some View {
        MarkedText(text)
            .font(header ? metrics.font(.body).weight(.semibold) : metrics.font(.body))
            .foregroundStyle(theme[.textPrimary])
            .multilineTextAlignment(alignment == .center ? .center : alignment == .trailing ? .trailing : .leading)
            .padding(.horizontal, metrics.space(.m))
            .padding(.vertical, metrics.space(.s))
            .frame(maxWidth: .infinity, alignment: alignment == .center ? .center : alignment == .trailing ? .trailing : .leading)
            .background(header ? theme[.bgElevated] : Color.clear)
            .overlay(Rectangle().strokeBorder(theme[.borderSubtle]))
    }
}

private struct MarkdownImage: View {
    let source: URL?
    let alt: String
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        Group {
            if let source, source.isFileURL, let image = NSImage(contentsOf: source) {
                Image(nsImage: image).resizable().scaledToFit()
                    .frame(maxWidth: image.size.width)
            } else if let source, !source.isFileURL {
                AsyncImage(url: source) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFit()
                    } else {
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .accessibilityLabel(Text(verbatim: alt))
    }

    private var placeholder: some View {
        Label { Text(verbatim: alt.isEmpty ? (source?.lastPathComponent ?? "") : alt) } icon: {
            Image(systemName: "photo")
        }
        .font(metrics.font(.footnote))
        .foregroundStyle(theme[.textTertiary])
    }
}
