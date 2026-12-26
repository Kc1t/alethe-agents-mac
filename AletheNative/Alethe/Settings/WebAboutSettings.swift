import AletheDesign
import AletheFoundation
import AppKit
import SwiftUI

struct WebAboutSettings: View {
    @Environment(\.metrics) private var metrics
    @State private var updates = SettingsUpdateController()

    private static var installed: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    var body: some View {
        SettingsPageForm("about") {
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: metrics.size(2)) {
                        Text(verbatim: "Alethe").font(metrics.font(size: 14, weight: .semibold))
                        Text(verbatim: "com.kc1t.alethe").font(metrics.font(size: 11))
                    }
                    Spacer(minLength: 0)
                    Text(verbatim: "v" + Self.installed)
                        .font(metrics.font(size: 15, weight: .bold).monospacedDigit())
                }
                .settingsRowSurface(.version)
            } header: { Text("settings.web.reference.prefs.aboutVersionTitle") }
              footer: { Text("settings.web.reference.prefs.aboutVersionDesc") }
            AboutCreatorSection()
            updatesSection
            AboutOlderVersionsSection(installed: Self.installed)
            AboutContributeSection()
            AboutInfoSection()
            TutorialsSection()
        }
    }

    private var updatesSection: some View {
        Section {
            if case .checking = updates.phase {
                WebBusyIndicator()
                Text("settings.updates.checking")
            } else if case .downloading = updates.phase {
                WebBusyIndicator()
                Text("settings.updates.downloading")
            } else if case .available = updates.phase {
                Text(verbatim: updates.version).font(metrics.font(size: 12, weight: .semibold))
                if !updates.notes.isEmpty { Text(verbatim: updates.notes).textSelection(.enabled) }
                Button("settings.updates.download") { Task { await updates.download() } }
            } else if case .ready = updates.phase {
                Button("settings.updates.openInstaller") { updates.openInstaller() }
                Text("settings.updates.manualInstall").font(metrics.font(size: 11))
            } else if updates.phase == .idle || updates.phase == .current || updates.phase == .failed {
                Button("settings.web.reference.prefs.aboutCheckUpdates") { Task { await updates.check() } }
                if updates.phase == .current { Text("settings.updates.current") }
                if !updates.error.isEmpty { Text(verbatim: updates.error).textSelection(.enabled) }
            }
        } header: { Text("settings.web.reference.prefs.aboutUpdatesTitle") }
          footer: { Text("settings.web.reference.prefs.aboutUpdatesDesc") }
    }
}

enum AboutLinks {
    static let repository = "https://github.com/" + NativeReleaseFeed.repository
    static let creator: [(label: String, symbol: String, url: String)] = [
        ("GitHub", "chevron.left.forwardslash.chevron.right", "https://github.com/Kc1t"),
        ("YouTube", "play.rectangle", "https://www.youtube.com/@kc_1t"),
        ("Instagram", "camera", "https://www.instagram.com/kc1t_dev"),
        ("LinkedIn", "person.crop.square", "https://www.linkedin.com/in/kaua-miguel"),
    ]

    static func open(_ address: String) {
        guard let url = URL(string: address) else { return }
        NSWorkspace.shared.open(url)
    }
}

private struct AboutLinkButton: View {
    let label: Text
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { Label { label } icon: { Image(systemName: symbol) } }
    }
}

private struct AboutCreatorSection: View {
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: metrics.size(3)) {
                Text(verbatim: "Kauã Miguel").font(metrics.font(size: 13, weight: .semibold))
                Text("settings.web.reference.prefs.aboutCreatorRole")
                    .font(metrics.font(size: 11)).foregroundStyle(theme[.fgMuted])
                Text("settings.web.reference.prefs.aboutCreatorBio")
                    .font(metrics.font(size: 12)).foregroundStyle(theme[.fg])
            }
            .settingsRowSurface(.standalone)
            HStack(spacing: metrics.size(8)) {
                ForEach(AboutLinks.creator, id: \.label) { link in
                    AboutLinkButton(label: Text(verbatim: link.label), symbol: link.symbol) {
                        AboutLinks.open(link.url)
                    }
                }
            }
            .settingsRowSurface(.toolbar)
            .accessibilityIdentifier("about.creatorLinks")
        } header: { Text("settings.web.reference.prefs.aboutCreatorTitle") }
          footer: { Text("settings.web.reference.prefs.aboutCreatorDesc") }
    }
}

private struct AboutContributeSection: View {
    @Environment(\.metrics) private var metrics

    var body: some View {
        Section {
            HStack(spacing: metrics.size(8)) {
                AboutLinkButton(label: Text("settings.web.reference.prefs.aboutReportBug"), symbol: "ladybug") {
                    AboutLinks.open(AboutLinks.repository + "/issues/new?template=bug_report.yml")
                }
                AboutLinkButton(label: Text("settings.web.reference.prefs.aboutRequestFeature"), symbol: "lightbulb") {
                    AboutLinks.open(AboutLinks.repository + "/issues/new?template=feature_request.yml")
                }
                AboutLinkButton(label: Text("settings.web.reference.prefs.aboutOpenPullRequest"),
                                symbol: "arrow.triangle.pull") { AboutLinks.open(AboutLinks.repository + "/compare") }
                AboutLinkButton(label: Text("settings.web.reference.prefs.aboutContributingGuide"), symbol: "book") {
                    AboutLinks.open(AboutLinks.repository + "/blob/main/CONTRIBUTING.md")
                }
            }
            .settingsRowSurface(.toolbar)
            .accessibilityIdentifier("about.contribute")
        } header: { Text("settings.web.reference.prefs.aboutContributeTitle") }
          footer: { Text("settings.web.reference.prefs.aboutContributeDesc") }
    }
}

private struct AboutInfoSection: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        Section {
            row("settings.web.reference.prefs.aboutLicense", Text(verbatim: "AGPL-3.0"), "arrow.up.right") {
                AboutLinks.open(AboutLinks.repository + "/blob/main/LICENSE")
            }
            row("settings.web.reference.prefs.aboutPrivacy", Text("settings.web.reference.prefs.aboutPrivacyAction"),
                "arrow.up.right") { AboutLinks.open(AboutLinks.repository + "/blob/main/docs/PRIVACY.md") }
            row("settings.web.reference.prefs.aboutSource",
                Text(verbatim: "github.com/" + NativeReleaseFeed.repository), "arrow.up.right") {
                AboutLinks.open(AboutLinks.repository)
            }
            row("settings.web.reference.prefs.aboutDataFolder", Text("settings.web.reference.prefs.aboutOpenFolder"),
                "folder") { environment.openDataFolder() }
            row("settings.web.reference.prefs.aboutLogsFolder", Text("settings.web.reference.prefs.aboutOpenFolder"),
                "folder") { openLogs() }
        } header: { Text("settings.web.reference.prefs.aboutInfoTitle") }
          footer: { Text("settings.web.reference.prefs.aboutInfoDesc") }
    }

    private func row(_ label: LocalizedStringKey, _ action: Text, _ symbol: String,
                     run: @escaping () -> Void) -> some View {
        LabeledContent(label) {
            Button(action: run) { Label { action } icon: { Image(systemName: symbol) } }
                .buttonStyle(.link)
        }
        .settingsRowSurface(.option)
    }

    private func openLogs() {
        guard let logs = environment.locations?.logs else { return }
        try? FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        NSWorkspace.shared.open(logs)
    }
}
