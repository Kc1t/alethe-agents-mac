import AletheChat
import AletheDesign
import AletheDocuments
import SwiftUI

struct ChatBlockView: View {
    let block: ChatBlock
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        if case .text(let text) = block {
            MarkdownBlocksView(blocks: MarkdownBlocks.parse(text.text))
                .textSelection(.enabled)
        } else if case .thinking(let thinking) = block {
            ChatThinkingView(block: thinking)
        } else if case .tool(let tool) = block {
            ChatToolBlockView(tool: tool)
        } else if case .plan(let plan) = block {
            planView(plan)
        } else if case .notice(let notice) = block {
            Text(verbatim: notice.notice)
                .font(metrics.font(.caption))
                .foregroundStyle(theme[.textTertiary])
        }
    }

    private func planView(_ plan: ChatPlanBlock) -> some View {
        VStack(alignment: .leading, spacing: metrics.space(.xs)) {
            ForEach(Array(plan.steps.enumerated()), id: \.offset) { _, step in
                Label(step.text, systemImage: Self.symbol(for: step.status))
                    .font(metrics.font(.footnote))
                    .foregroundStyle(theme[step.status == .completed ? .textTertiary : .textPrimary])
            }
        }
    }

    private static func symbol(for status: ChatPlanStepStatus) -> String {
        if status == .completed { return "checkmark.circle" }
        return status == .inProgress ? "circle.dotted" : "circle"
    }
}

struct ChatThinkingView: View {
    let block: ChatThinkingBlock
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var open = false

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            Text(verbatim: block.text)
                .font(metrics.font(.footnote))
                .foregroundStyle(theme[.textSecondary])
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text("chat.thought")
                .font(metrics.font(.footnote))
                .foregroundStyle(theme[.textTertiary])
        }
    }
}
