import AletheDesign
import AletheOrchestrator
import SwiftUI

struct WorkerFeedView<Lead: View, Empty: View>: View {
    static var pinnedSlack: Double { 24 }

    let items: [WorkerActivityItem]
    let hidden: Int
    @ViewBuilder let lead: Lead
    @ViewBuilder let empty: Empty
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var pinned = true

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: metrics.space(.s)) {
                    lead
                    if hidden > 0 {
                        Text(verbatim: String(format: String(localized: "workerPane.earlierHidden"), hidden))
                            .font(metrics.font(.caption))
                            .foregroundStyle(theme[.textTertiary])
                    }
                    if items.isEmpty {
                        empty
                    } else {
                        ForEach(items) { WorkerActivityRow(item: $0) }
                    }
                }
                .padding(metrics.space(.m))
            }
            .scrollPosition($position)
            .defaultScrollAnchor(.bottom)
            .onScrollGeometryChange(for: ChatScrollGeometry.self, of: ChatScrollGeometry.init, action: scrolled)
            if !pinned {
                Button("workerPane.jumpToLatest", systemImage: "arrow.down", action: jump)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .padding(metrics.space(.m))
                    .accessibilityIdentifier("worker.jumpToLatest")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func scrolled(_ old: ChatScrollGeometry, _ new: ChatScrollGeometry) {
        if new.height > old.height, pinned {
            position.scrollTo(edge: .bottom)
            return
        }
        pinned = new.distance <= Self.pinnedSlack
    }

    private func jump() {
        pinned = true
        position.scrollTo(edge: .bottom)
    }
}

struct WorkerDiffView: View {
    let diff: String?
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    private var lines: [String] { (diff ?? "").components(separatedBy: "\n") }

    var body: some View {
        ScrollView([.vertical, .horizontal]) {
            if let diff {
                if diff.isEmpty {
                    Text("diff.empty").foregroundStyle(theme[.textTertiary])
                } else {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            Text(verbatim: line).foregroundStyle(theme[Self.token(line)])
                        }
                    }
                }
            } else {
                Text("orchestrator.diffLoading").foregroundStyle(theme[.textTertiary])
            }
        }
        .font(metrics.font(.footnote).monospaced())
        .padding(metrics.space(.m))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    static func token(_ line: String) -> ThemeToken {
        if line.hasPrefix("+++") || line.hasPrefix("---") { return .textSecondary }
        if line.hasPrefix("+") { return .statusWorking }
        if line.hasPrefix("-") { return .statusOffline }
        return line.hasPrefix("@@") ? .accent : .textSecondary
    }
}
