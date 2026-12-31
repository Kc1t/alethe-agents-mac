import AletheDesign
import AletheModel
import SwiftUI

struct HomeAlethe: View {
    private static let recentSeconds: TimeInterval = 600
    let workspace: WorkspaceModel
    let typing: Bool
    let needsAgent: Bool
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @State private var learning = false
    @State private var page = 0
    @State private var openedAt = Date()
    @AppStorage("home.news.openedVersion") private var openedNewsVersion = ""

    private var hasUnopenedNews: Bool {
        HomeNews.isUnopened(version: BundledRelease.current.version, openedVersion: openedNewsVersion,
                            hasProjects: !workspace.document.projects.isEmpty)
    }

    private var mood: HomeMood {
        let waiting = environment.contentPanes.chats.snapshots.values.contains { !$0.approvals.isEmpty }
        return HomeMood.choose(typing: typing, installed: !needsAgent, attention: (waiting, recentlyFinished),
                               hour: Calendar.current.component(.hour, from: Date()))
    }

    private var recentlyFinished: Bool {
        environment.terminals.activity.contains { tab, activity in
            guard activity == .done, let date = environment.terminals.activityChangedAt[tab] else { return false }
            return date > openedAt && Date().timeIntervalSince(date) < Self.recentSeconds
        }
    }

    var body: some View {
        Button(action: open) {
            HomeCharacter(mood: mood, news: hasUnopenedNews)
                .frame(width: metrics.size(90), height: metrics.size(90))
                .contentShape(Rectangle().inset(by: metrics.size(14)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("home.learn.title"))
        .accessibilityIdentifier("home.alethe")
        .help(Text("home.learn.title"))
        .sheet(isPresented: $learning) { HomeLearnSheet(page: $page) }
    }

    private func open() {
        page = hasUnopenedNews ? HomeLearnSheet.newsPage : 0
        openedNewsVersion = BundledRelease.current.version
        learning = true
    }
}
