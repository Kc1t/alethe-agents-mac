import AletheAgents
import AletheDesign
import AletheModel
import AppKit
import SwiftUI

struct HomeView: View {
    let workspace: WorkspaceModel
    @Environment(AppEnvironment.self) var environment
    @Environment(\.theme) var theme
    @Environment(\.metrics) var metrics
    @State private var appeared = false
    @State private var activityDays: [ActivityDays.Day] = []

    var body: some View {
        if metrics.isWebInterface { HomeCompactHome(workspace: workspace) } else { nativeBody }
    }

    private var nativeBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: metrics.size(24)) {
                VStack(alignment: .leading, spacing: metrics.space(.xxl)) {
                    Spacer(minLength: metrics.size(28))
                    HomeHero(streak: ActivityDays.streak(activityDays))
                        .frame(maxWidth: .infinity)
                    QuickLaunch(workspace: workspace)
                        .frame(maxWidth: .infinity)
                    newButtons
                    Spacer(minLength: metrics.size(42))
                    SetupWalkthroughView(workspace: workspace)
                }
                .frame(minHeight: metrics.size(430))
                .entrance(appeared, step: 0, reduced: metrics.reducesMotion, rise: metrics.size(8))
                HStack(alignment: .top, spacing: metrics.space(.xxl)) {
                    RecentProjects(workspace: workspace)
                    HomeActions().frame(width: metrics.size(240))
                }
                .entrance(appeared, step: 1, reduced: metrics.reducesMotion, rise: metrics.size(8))
                VStack(alignment: .leading, spacing: metrics.size(24)) {
                    UsageStrip()
                    ActivityGraph(days: $activityDays)
                    TimeAnalytics()
                    NotificationList(isHome: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .aletheCard()
                    HomeFooter()
                }
                .entrance(appeared, step: 2, reduced: metrics.reducesMotion, rise: metrics.size(8))
            }
            .frame(maxWidth: metrics.size(940), alignment: .leading)
            .padding(.horizontal, metrics.size(28))
            .padding(.bottom, metrics.size(18))
            .frame(maxWidth: .infinity)
        }
        .background(theme[.bg])
        .onAppear { appeared = true }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home")
    }

    private var newButtons: some View {
        HStack(spacing: metrics.space(.xl)) {
            Button { environment.editorRequest = .newTerminal(nil) } label: {
                Label { Text("home.action.newTerminal") } icon: { WebIcon("terminal").webProfileSized(14) }
            }
            Button { environment.editorRequest = .newProject(.ungrouped) } label: {
                Label { Text("home.action.newProject") } icon: { WebIcon("folder.badge.plus").webProfileSized(14) }
            }
        }
        .buttonStyle(.link)
        .font(metrics.font(.footnote))
        .frame(maxWidth: .infinity)
    }
}

extension View {
    func entrance(_ appeared: Bool, step: Int, reduced: Bool, rise: CGFloat) -> some View {
        opacity(appeared || reduced ? 1 : 0)
            .offset(y: appeared || reduced ? 0 : rise)
            .animation(reduced ? nil : .easeOut(duration: 0.28).delay(Double(step) * 0.06), value: appeared)
    }
}

struct HomeSectionHeader: View {
    let title: LocalizedStringKey
    var count: Int?
    @Environment(\.theme) var theme
    @Environment(\.metrics) var metrics

    var body: some View {
        HStack(spacing: metrics.size(metrics.isWebInterface ? 10 : 6)) {
            if metrics.isWebInterface {
                Text(title).textCase(.uppercase)
                    .font(metrics.font(size: 11, weight: .medium))
                    .tracking(metrics.size(1.4)).foregroundStyle(theme[.textTertiary])
                if let count {
                    Text(verbatim: "\(count)").font(metrics.monoFont(size: 10))
                        .foregroundStyle(theme[.textTertiary])
                        .padding(.horizontal, metrics.size(6)).padding(.vertical, metrics.size(1))
                        .background(theme[.bgElevated], in: Capsule())
                        .overlay(Capsule().strokeBorder(theme[.border], lineWidth: metrics.size(1)))
                }
            } else {
                AletheSectionLabel(Text(title), tracking: 1.4, color: .textTertiary)
                if let count { AletheCountPill(count, monospaced: true) }
            }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

enum HomeFormat {
    static func duration(ms: UInt64) -> String {
        let minutes = Int((Double(ms) / 60_000).rounded())
        let units: Set<Duration.UnitsFormatStyle.Unit> = minutes < 60 ? [.minutes] : [.hours, .minutes]
        return Duration.seconds(minutes * 60).formatted(.units(allowed: units, width: .narrow))
    }
}
