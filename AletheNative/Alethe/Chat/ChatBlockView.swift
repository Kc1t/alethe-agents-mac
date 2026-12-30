import AletheChat
import AletheDesign
import AletheDocuments
import SwiftUI

@MainActor
enum ChatMarkdownCache {
    private static let limit = 400
    private static var parsed: [String: [MarkdownBlock]] = [:]

    static func blocks(_ text: String) -> [MarkdownBlock] {
        if let known = parsed[text] { return known }
        if parsed.count >= limit { parsed.removeAll(keepingCapacity: true) }
        let blocks = MarkdownBlocks.parse(text)
        parsed[text] = blocks
        return blocks
    }
}

struct ChatBlockView: View {
    let block: ChatBlock
    var nested = false
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        if case .text(let text) = block {
            VStack(alignment: .leading, spacing: 0) {
                MarkdownBlocksView(blocks: ChatMarkdownCache.blocks(text.text))
                    .environment(\.markdownChatStyle, true)
                ChatVideoEmbeds(text: text.text)
            }
                .padding(.horizontal, metrics.size(nested ? 12 : 0))
                .padding(.vertical, metrics.size(nested ? 6 : 0))
        } else if case .thinking(let thinking) = block {
            ChatStepRow(icon: ("brain", "brain"), title: Text("chat.thought"),
                        argument: thinking.durationMs.map(ChatText.seconds) ?? "",
                        opens: !thinking.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                ChatClippedScroll(limit: 280) { prose(thinking.text) }
            }
        } else if case .tool(let tool) = block {
            ChatToolBlockView(tool: tool)
        } else if case .plan(let plan) = block {
            ChatStepRow(icon: ("checklist", "list-todo"), title: Text("chat.todos.title"),
                        argument: plan.explanation ?? "",
                        summary: "\(plan.steps.filter { $0.status == .completed }.count)/\(plan.steps.count)",
                        opens: !plan.steps.isEmpty) {
                prose(plan.steps.map { Self.mark($0.status) + " " + $0.text }.joined(separator: "\n"))
            }
        }
    }

    private func prose(_ text: String) -> some View {
        Text(verbatim: text)
            .font(metrics.font(size: 12.5))
            .lineSpacing(metrics.size(4))
            .foregroundStyle(theme[.fgMuted])
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func mark(_ status: ChatPlanStepStatus) -> String {
        if status == .completed { return "✓" }
        return status == .inProgress ? "›" : "·"
    }
}

struct ChatNoticeLine: View {
    let notice: ChatNoticeBlock
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        HStack(spacing: metrics.size(10)) {
            rule
            Text(verbatim: notice.tokens.map { format("chat.notice.compactedFrom", ChatText.tokens($0)) }
                ?? String(localized: "chat.notice.compacted"))
                .font(metrics.font(size: 11.5))
                .foregroundStyle(theme[.fgFaint])
                .fixedSize()
            rule
        }
    }

    private var rule: some View { theme[.border].frame(height: metrics.size(1)) }
}

enum ChatSegment {
    case steps([ChatBlock])
    case single(ChatBlock)
    case notice(ChatNoticeBlock)

    static func split(_ blocks: [ChatBlock], fold: ChatOrchestrationFold) -> [ChatSegment] {
        var segments: [ChatSegment] = []
        var steps: [ChatBlock] = []
        func flush() {
            if !steps.isEmpty { segments.append(.steps(steps)) }
            steps = []
        }
        for block in blocks where !fold.hides(block) {
            if case .unknown = block { continue }
            if case .tool(let tool) = block, ChatToolBlockView.isOffer(tool) { continue }
            if case .notice(let notice) = block {
                flush()
                segments.append(.notice(notice))
            } else if case .text = block {
                flush()
                segments.append(.single(block))
            } else {
                steps.append(block)
            }
        }
        flush()
        return segments
    }
}
