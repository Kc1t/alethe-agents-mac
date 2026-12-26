import AletheAgents
import AletheDesign
import SwiftUI

struct OpenRouterUsageCard: View {
    @Environment(AppEnvironment.self) var environment
    @Environment(\.metrics) var metrics
    @Environment(\.theme) var theme
    @State var managing = false

    var usage: OpenRouterUsage? { environment.usage.openRouter }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(14)) {
            header
            if let usage, usage.status == .ready {
                reading(usage)
            } else if usage == nil, environment.usage.refreshingOpenRouter {
                ProgressView().controlSize(.small)
            } else {
                empty
            }
            Spacer(minLength: 0)
        }
        .task { if environment.usage.openRouter == nil { await environment.usage.refreshOpenRouter() } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("usage.openrouter")
    }

    private var header: some View {
        HStack(spacing: metrics.size(9)) {
            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath").webProfileSized(14)
                .foregroundStyle(theme[.accent])
                .frame(width: metrics.size(26), height: metrics.size(26))
                .background(theme[.accent].opacity(0.14), in: RoundedRectangle(cornerRadius: metrics.size(7)))
                .overlay(RoundedRectangle(cornerRadius: metrics.size(7))
                    .strokeBorder(theme[.accent].opacity(0.26), lineWidth: metrics.size(1)))
            Text(verbatim: "openrouter").font(metrics.font(size: 13.5, weight: .medium)).lineLimit(1)
            if let plan {
                Text(verbatim: plan).font(metrics.monoFont(size: 9.5)).foregroundStyle(theme[.textTertiary])
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button { Task { await environment.usage.refreshOpenRouter() } } label: {
                Image(systemName: "arrow.clockwise").resizable().scaledToFit()
                    .frame(width: metrics.size(12), height: metrics.size(12))
            }
            .buttonStyle(AletheIconButtonStyle(side: 24)).help(Text("cost.refresh"))
            .disabled(environment.usage.refreshingOpenRouter)
        }
    }

    private var plan: String? {
        guard let usage, usage.status == .ready else { return nil }
        if let source = usage.headline?.source { return Self.sourceName(source) }
        return usage.key?.isFreeTier == true ? String(localized: "usage.openrouter.freeTier") : nil
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: metrics.size(6)) {
            Text(verbatim: emptyTitle).font(metrics.font(size: 12.5, weight: .medium))
                .foregroundStyle(theme[.textTertiary])
            Text("usage.openrouter.noKeyHint").font(metrics.font(size: 11)).foregroundStyle(theme[.textQuaternary])
                .fixedSize(horizontal: false, vertical: true)
            if let usage { OpenRouterKeyForm(hasKey: usage.hasManagementKey) }
        }
    }

    private var emptyTitle: String {
        guard let usage else { return String(localized: "home.bottom.usageUnavailable") }
        if usage.status == .noKey { return String(localized: "usage.openrouter.noKey") }
        guard usage.keyError == .auth || usage.managementError == .auth else {
            return String(localized: "home.bottom.usageUnavailable")
        }
        return String(localized: "usage.openrouter.keyRejected")
    }

    static func sourceName(_ source: OpenRouterUsage.Source) -> String {
        if source == .account { return String(localized: "usage.openrouter.source.account") }
        if source == .key { return String(localized: "usage.openrouter.source.key") }
        return String(localized: "usage.openrouter.source.budget")
    }

    static func days(_ days: Double?) -> String {
        guard let days else { return "—" }
        return String(format: String(localized: "usage.openrouter.daysShort"), Int(max(0, days.rounded())))
    }
}
