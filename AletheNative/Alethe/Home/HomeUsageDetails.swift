import AletheAgents
import AletheDesign
import AletheModel
import SwiftUI

struct UsageSpendRow: View {
    let spend: UsageSpend
    let accent: ThemeToken
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: metrics.size(7)) {
            HStack(alignment: .firstTextBaseline, spacing: metrics.size(8)) {
                Text("usage.spend.title").font(metrics.font(size: 11.5)).foregroundStyle(theme[.textSecondary])
                Text(verbatim: UsageFormat.spendState(spend)).font(metrics.monoFont(size: 9.5))
                    .foregroundStyle(theme[.textTertiary]).lineLimit(1)
                Spacer(minLength: 0)
                Text(verbatim: UsageFormat.spend(spend)).font(metrics.monoFont(size: 11))
                    .foregroundStyle(theme[.fgMuted]).lineLimit(1)
            }
            if let percent = spend.percent {
                GeometryReader { geometry in
                    RoundedRectangle(cornerRadius: metrics.size(3)).fill(theme[.bgElevated])
                        .overlay(alignment: .leading) {
                            RoundedRectangle(cornerRadius: metrics.size(3)).fill(theme[level(percent)])
                                .frame(width: geometry.size.width * max(0, min(percent, 100)) / 100)
                        }
                }.frame(height: metrics.size(6))
            }
        }
        .padding(.top, metrics.size(13))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.usage.spend")
    }

    private func level(_ percent: Double) -> ThemeToken {
        percent >= 80 ? .statusOffline : percent >= 50 ? .statusWaiting : accent
    }
}

struct UsageFreshness: View {
    let provider: AgentKind
    let fetchedAt: Date?
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            HStack(spacing: metrics.size(6)) {
                if let reason = staleReason {
                    Image(systemName: "exclamationmark.triangle").webProfileSized(10)
                        .foregroundStyle(theme[.statusWaiting])
                    Text(verbatim: reason).lineLimit(1).truncationMode(.tail).help(Text(verbatim: reason))
                }
                Spacer(minLength: 0)
                if let fetchedAt {
                    Text(verbatim: UsageFormat.updated(fetchedAt, now: context.date)).lineLimit(1)
                        .foregroundStyle(theme[.textQuaternary])
                }
            }
        }
        .accessibilityIdentifier("home.usage.freshness.\(provider.rawValue)")
    }

    private var staleReason: String? {
        guard environment.usage.stale.contains(provider) else { return nil }
        return UsageFormat.staleReason(environment.usage.staleReason[provider])
    }
}
