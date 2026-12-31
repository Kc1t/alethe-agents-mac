import AletheAgents
import AletheDesign
import AletheModel
import SwiftUI

struct HomeCompactFooter: View {
    let installed: [AgentKind]
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.openSettings) private var openSettings
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var usageOpen = false
    @State private var reportOpen = false
    @State private var streak = 0

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: metrics.size(18)) { usage; actions }
            VStack(alignment: .leading, spacing: metrics.size(8)) {
                usage
                HStack { actions }
            }
        }
        .font(metrics.font(size: 12)).foregroundStyle(theme[.fgMuted])
        .padding(.horizontal, metrics.size(20)).padding(.vertical, metrics.size(9))
        .background(theme[.bg])
        .overlay(alignment: .top) { theme[.border].frame(height: metrics.size(1)) }
        .task(id: environment.activity.revision) {
            let days = await environment.activity.days(ActivityStats.lastDays(366))
            streak = HomeActivity.streak(newestFirst: days.reversed().map {
                $0.totals.totals.userActiveMs > 0 || $0.totals.totals.agentSumMs > 0
            })
        }
        .sheet(isPresented: $usageOpen) { HomeUsageSheet() }
        .sheet(isPresented: $reportOpen) { HomeReportSheet() }
    }

    private var usage: some View {
        HStack(spacing: metrics.size(16)) {
            if !installed.isEmpty, environment.usage.allowedProviders.isEmpty {
                Button("home.usage.show") {
                    environment.settingsTab = .integrations
                    openSettings()
                }.buttonStyle(.plain)
            }
            ForEach(UsageMonitor.webProviders, id: \.self) { provider in
                if environment.usage.allows(provider), let data = environment.usage.usage[provider],
                   data.status == .ready, let window = headline(data) {
                    HStack(spacing: metrics.size(7)) {
                        AgentLogo(agent: provider.rawValue, size: 14)
                        ProgressView(value: min(100, max(0, window.usedPercent)), total: 100)
                            .frame(width: metrics.size(54))
                            .tint(theme[AgentTokens.accent(for: provider.rawValue)])
                        Text(verbatim: "\(Int(window.usedPercent.rounded()))%")
                    }.help(Text(verbatim: AgentLabels.name(for: provider.rawValue)))
                }
            }
            if streak >= 2 {
                Label { Text(String(format: String(localized: "home.activity.streak"), streak)) } icon: {
                    Image(systemName: "flame")
                }
            }
        }
    }

    private func headline(_ data: ProviderUsage) -> UsageWindow? {
        data.windows.first(where: { $0.label == "5h" }) ?? data.windows.first(where: { $0.label == "7d" })
    }

    @ViewBuilder private var actions: some View {
        Button { usageOpen = true } label: { Label("home.usageTime", systemImage: "chart.bar") }.buttonStyle(.plain)
        Spacer(minLength: 0)
        Button { reportOpen = true } label: { Label("home.report.button", systemImage: "ladybug") }
            .buttonStyle(AletheButtonStyle(size: .small)).accessibilityIdentifier("home.report")
    }
}

private struct HomeUsageSheet: View {
    @Environment(\.metrics) private var metrics
    @State private var days: [ActivityDays.Day] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: metrics.size(20)) {
                HStack {
                    Text("home.usageTime").font(metrics.font(size: 16, weight: .semibold))
                    Spacer()
                    HomeSheetClose()
                }
                UsageStrip(homeActivityDays: $days, webContainerWidth: metrics.size(640))
                TimeAnalytics()
                if days.map(\.count).allSatisfy({ $0 == 0 }) { Text("home.usage.empty") }
            }.padding(metrics.size(22))
        }.frame(width: metrics.size(680), height: metrics.size(580))
    }
}
