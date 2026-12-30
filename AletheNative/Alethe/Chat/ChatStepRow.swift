import AletheChat
import AletheDesign
import SwiftUI

struct ChatStepRow<Detail: View>: View {
    let icon: (symbol: String, lucide: String)
    let title: Text
    var argument = ""
    var summary = ""
    var failed = false
    var errored = false
    var running = false
    var since: Double?
    var progress: String?
    let opens: Bool
    @ViewBuilder let detail: () -> Detail
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatWidth) private var width
    @State private var open = false
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { if opens { open.toggle() } } label: { row }
                .buttonStyle(.plain)
                .onHover { hovering = $0 }
                .accessibilityAddTraits(open ? .isSelected : [])
            if open {
                theme[.borderSubtle].frame(height: metrics.size(1))
                detail()
                    .padding(.vertical, metrics.size(10))
                    .padding(.leading, metrics.size(34))
                    .padding(.trailing, metrics.size(12))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme[.bgSunken])
                    .environment(\.markdownFind, nil)
            }
        }
    }

    private var row: some View {
        HStack(spacing: metrics.size(9)) {
            WebIcon(icon.symbol, lucide: icon.lucide).webProfileSized(14)
            title
                .font(metrics.font(size: 12, weight: .medium))
                .foregroundStyle(theme[.fg])
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(1)
            if width > metrics.size(ChatLayout.tight) {
                Text(verbatim: argument)
                    .font(metrics.monoFont(size: 11.5))
                    .foregroundStyle(theme[.fgFaint])
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 0)
            trailing
        }
        .foregroundStyle(theme[.fgMuted])
        .padding(.horizontal, metrics.size(12))
        .frame(height: metrics.size(32))
        .background(theme[.panelHover].opacity(hovering ? 1 : 0))
        .contentShape(Rectangle())
    }

    private var trailing: some View {
        HStack(spacing: metrics.size(8)) {
            if running {
                if let progress {
                    Text(verbatim: progress)
                        .foregroundStyle(theme[.fgMuted])
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: metrics.size(220))
                }
                if let since { ChatElapsed(since: since) }
                AletheActivitySpinner(.fgMuted)
            } else {
                if failed { WebIcon("xmark").webProfileSized(12) }
                Text(verbatim: summary)
                if opens {
                    WebIcon("chevron.right").webProfileSized(12)
                        .rotationEffect(.degrees(open ? 90 : 0))
                }
            }
        }
        .font(metrics.monoFont(size: 10.5))
        .foregroundStyle(theme[errored ? .statusOffline : .fgFaint])
        .fixedSize()
        .layoutPriority(2)
    }
}

struct ChatElapsed: View {
    let since: Double

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(verbatim: ChatText.seconds(context.date.timeIntervalSince1970 * 1_000 - since))
        }
    }
}

struct ChatStepsCard: View {
    let blocks: [ChatBlock]
    var nested = false
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                if index > 0 { theme[.borderSubtle].frame(height: metrics.size(1)) }
                ChatBlockView(block: block, nested: nested)
            }
        }
        .modifier(ChatCard(radius: metrics.radius(.md), fill: nested ? .bgElevated : .bg))
    }
}
