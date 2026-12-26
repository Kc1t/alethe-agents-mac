import AletheDesign
import AletheFoundation
import AppKit
import SwiftUI

struct AboutOlderVersionsSection: View {
    let installed: String
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var releases: [NativeRelease]?
    @State private var loading = false
    @State private var error = ""

    var body: some View {
        Section {
            if let releases {
                if releases.isEmpty {
                    Text(verbatim: format("settings.web.reference.prefs.aboutOlderEmpty", installed))
                        .font(metrics.font(size: 12)).foregroundStyle(theme[.fgMuted])
                } else {
                    ForEach(releases, id: \.tag) { release in row(release) }
                }
            } else {
                Button { Task { await load() } } label: {
                    Label(loading ? LocalizedStringKey("settings.web.reference.prefs.aboutOlderLoading")
                          : "settings.web.reference.prefs.aboutOlderShow", systemImage: "clock.arrow.circlepath")
                }
                .disabled(loading)
                .accessibilityIdentifier("about.olderShow")
            }
            if !error.isEmpty {
                Text(verbatim: format("settings.web.reference.prefs.aboutOlderError", error))
                    .font(metrics.font(size: 11)).foregroundStyle(theme[.statusOffline]).textSelection(.enabled)
            }
            Button { AboutLinks.open(AboutLinks.repository + "/releases") } label: {
                Label("settings.web.reference.prefs.aboutOlderAll", systemImage: "arrow.up.right")
            }
            .buttonStyle(.link)
        } header: { Text("settings.web.reference.prefs.aboutOlderTitle") }
          footer: { Text("settings.web.reference.prefs.aboutOlderDesc") }
    }

    private func row(_ release: NativeRelease) -> some View {
        HStack(spacing: metrics.size(8)) {
            Text(verbatim: "v" + release.version.text).font(metrics.monoFont(size: 12, weight: .semibold))
            if let published = release.published {
                Text(published, format: .dateTime.day().month(.abbreviated).year())
                    .font(metrics.font(size: 11)).foregroundStyle(theme[.fgMuted])
            }
            Spacer(minLength: 0)
            Button { NSWorkspace.shared.open(release.page) } label: {
                Label("settings.web.reference.prefs.aboutOlderDownload", systemImage: "arrow.down.circle")
            }
            .help(Text("settings.web.reference.prefs.aboutOlderDownloadHint"))
        }
        .settingsRowSurface(.option)
        .accessibilityIdentifier("about.older.\(release.tag)")
    }

    private func load() async {
        loading = true
        error = ""
        defer { loading = false }
        do {
            releases = NativeReleaseFeed.older(than: installed, in: try await NativeReleaseFeed.load())
        } catch let failure {
            error = failure.localizedDescription
        }
    }
}
