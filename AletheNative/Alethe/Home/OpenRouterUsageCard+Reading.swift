import AletheAgents
import AletheDesign
import SwiftUI

extension OpenRouterUsageCard {
    func reading(_ usage: OpenRouterUsage) -> some View {
        VStack(alignment: .leading, spacing: metrics.size(12)) {
            hero(usage)
            VStack(spacing: metrics.size(11)) {
                ForEach(meters(usage)) { meter in OpenRouterMeterRow(meter: meter) }
            }
            stats(usage)
            if !usage.hasManagementKey || managing {
                OpenRouterKeyForm(hasKey: usage.hasManagementKey) { managing = false }
            }
            foot(usage)
        }
    }

    private func hero(_ usage: OpenRouterUsage) -> some View {
        let spentMonth = usage.key?.usageMonthly
        let spentWeek = usage.activity?.spend7d ?? usage.key?.usageWeekly
        let critical = (usage.headline?.usedPercent ?? 0) >= 80 || (usage.daysLeft.map { $0 <= 3 } ?? false)
        return VStack(alignment: .leading, spacing: metrics.size(4)) {
            HStack(alignment: .firstTextBaseline, spacing: metrics.size(8)) {
                Text(verbatim: usage.headline.map { UsageFormat.percent($0.usedPercent) }
                     ?? UsageFormat.usd(spentMonth ?? spentWeek ?? 0))
                    .font(metrics.monoFont(size: 24, weight: .semibold)).foregroundStyle(theme[.fg])
                Spacer(minLength: 0)
                if usage.headline != nil {
                    Text(verbatim: Self.days(usage.daysLeft)).font(metrics.monoFont(size: 10.5, weight: .medium))
                        .foregroundStyle(theme[critical ? .statusOffline : .fgMuted])
                }
            }
            Text(verbatim: heroLine(usage, spentMonth: spentMonth))
                .font(metrics.monoFont(size: 11)).foregroundStyle(theme[critical ? .statusOffline : .textTertiary])
                .lineLimit(2)
        }
    }

    private func heroLine(_ usage: OpenRouterUsage, spentMonth: Double?) -> String {
        guard let headline = usage.headline else {
            let spent = spentMonth == nil ? String(localized: "usage.openrouter.spentWeek")
                : String(localized: "usage.openrouter.spentMonth")
            return "\(spent) · \(String(localized: "usage.openrouter.noCap"))"
        }
        let used = String(format: String(localized: "usage.openrouter.usedOf"), UsageFormat.usd(headline.totalUSD))
        let left = String(format: String(localized: "usage.openrouter.left"), UsageFormat.usd(headline.remainingUSD))
        return "\(used) · \(left)"
    }

    private func meters(_ usage: OpenRouterUsage) -> [OpenRouterMeter] {
        var meters: [OpenRouterMeter] = []
        if let account = usage.account {
            meters.append(OpenRouterMeter(label: Self.sourceName(.account), used: account.totalUsage,
                                          total: account.totalCredits))
        }
        if let key = usage.key, let limit = key.limit, limit > 0 {
            meters.append(OpenRouterMeter(label: Self.sourceName(.key), used: limit - (key.limitRemaining ?? 0),
                                          total: limit, reset: key.limitReset))
        }
        if let budget = usage.budget, budget.limitUSD > 0 {
            meters.append(OpenRouterMeter(label: Self.sourceName(.budget), used: budget.spendUSD,
                                          total: budget.limitUSD, resetsAt: OpenRouterMeter.date(budget.resetsAt)))
        }
        let spent = usage.activity?.spend30d ?? 0
        for model in usage.activity?.topModels.prefix(3) ?? [] {
            meters.append(OpenRouterMeter(model: model, spent30d: spent))
        }
        return meters
    }

    private func stats(_ usage: OpenRouterUsage) -> some View {
        let week = usage.activity?.spend7d ?? usage.key?.usageWeekly
        let month = usage.activity?.spend30d ?? usage.key?.usageMonthly
        let cells = [
            OpenRouterStat(label: "usage.openrouter.today", value: usage.key.map { UsageFormat.usd($0.usageDaily) }),
            OpenRouterStat(label: "usage.openrouter.last7d", value: week.map(UsageFormat.usd)),
            OpenRouterStat(label: usage.activity == nil ? "usage.openrouter.month" : "usage.openrouter.last30d",
                           value: month.map(UsageFormat.usd)),
            OpenRouterStat(label: "usage.openrouter.perDay", value: usage.dailyBurnUSD.map(UsageFormat.usd)),
            OpenRouterStat(label: "usage.openrouter.daysLeft", value: Self.days(usage.daysLeft),
                           critical: usage.daysLeft.map { $0 <= 3 } ?? false),
            OpenRouterStat(label: "usage.openrouter.requests30d", value: usage.activity.map { String($0.requests30d) }),
        ]
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: metrics.size(14)), GridItem(.flexible())],
                         alignment: .leading, spacing: metrics.size(9)) {
            ForEach(cells.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: metrics.size(2)) {
                    Text(cells[index].label).font(metrics.font(size: 10)).foregroundStyle(theme[.textQuaternary])
                    Text(verbatim: cells[index].value ?? "—").font(metrics.monoFont(size: 12))
                        .foregroundStyle(theme[cells[index].critical ? .statusOffline : .fgMuted]).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.top, metrics.size(12))
        .overlay(alignment: .top) { theme[.borderSubtle].frame(height: metrics.size(1)) }
    }

    private func foot(_ usage: OpenRouterUsage) -> some View {
        let sources = [usage.account.map { _ in Self.sourceName(.account) },
                       usage.key?.limit.map { _ in Self.sourceName(.key) },
                       usage.budget.map { _ in Self.sourceName(.budget) }].compactMap(\.self)
        return HStack(spacing: metrics.size(8)) {
            Text(verbatim: sources.isEmpty ? Self.sourceName(.key) : sources.joined(separator: " · ")).lineLimit(1)
            Spacer(minLength: 0)
            if usage.hasManagementKey {
                Button { managing.toggle() } label: { Label("usage.openrouter.keyManage", systemImage: "key") }
                    .buttonStyle(.plain).accessibilityIdentifier("usage.openrouter.manageKey")
            } else {
                Text("usage.openrouter.keyMissingShort")
            }
        }
        .font(metrics.monoFont(size: 10.5)).foregroundStyle(theme[.textTertiary])
        .padding(.top, metrics.size(10))
        .overlay(alignment: .top) { theme[.borderSubtle].frame(height: metrics.size(1)) }
    }
}
