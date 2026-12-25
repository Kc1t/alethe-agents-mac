import AletheDesign
import AletheFoundation
import Foundation
import SwiftUI

struct SidebarUpdateChip: View {
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(AppEnvironment.self) private var environment
    @State private var release: SidebarNativeRelease?
    @State private var hovering = false

    var body: some View {
        Group {
            if let release {
                Button {
                    if metrics.isWebInterface { environment.editorRequest = .updateAvailable(release) } else { openURL(release.page) }
                } label: {
                    HStack(spacing: metrics.size(7)) {
                        Image(systemName: "arrow.up.circle").webProfileSized(13)
                            .font(metrics.font(size: 13))
                            .foregroundStyle(theme[.statusWorking])
                        Text("sidebar.web.updateAvailable")
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: release.version)
                            .monospacedDigit()
                            .foregroundStyle(theme[.fgMuted].opacity(0.85))
                    }
                    .font(metrics.font(size: 11.5))
                    .foregroundStyle(theme[hovering ? .fg : .fgMuted])
                    .padding(.vertical, metrics.size(6))
                    .padding(.horizontal, metrics.size(9))
                    .background(theme[hovering ? .panelHover : .panel],
                                in: RoundedRectangle(cornerRadius: metrics.size(8)))
                    .overlay(RoundedRectangle(cornerRadius: metrics.size(8))
                        .strokeBorder(theme[hovering ? .accentBorder : .border], lineWidth: metrics.size(1)))
                }
                .buttonStyle(.plain)
                .animation(Motion.SidebarEffect.quickNavigation.animation(
                    reduceMotion: metrics.reducesMotion, clean: metrics.style == .clean), value: hovering)
                .onHover { hovering = $0 }
                .padding(.horizontal, metrics.size(8))
                .padding(.bottom, metrics.size(6))
                .help(Text(verbatim: String(format: String(localized: "sidebar.web.updateTitle"), release.version)))
                .accessibilityIdentifier("sidebar.updateAvailable")
            }
        }
        .task {
            release = await SidebarNativeRelease.check()
        }
    }
}

struct SidebarNativeRelease: Hashable, Sendable {
    let version: String
    let displayVersion: String
    let page: URL
    let notes: String
    let published: Date?

    private init(_ release: NativeRelease) {
        version = release.tag
        displayVersion = release.version.text
        page = release.page
        notes = release.notes
        published = release.published
    }

    static var installedVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    static func check() async -> Self? {
        guard let releases = try? await NativeReleaseFeed.load() else { return nil }
        return NativeReleaseFeed.update(from: installedVersion, in: releases).map(Self.init)
    }

    static func recent(limit: Int = 6) async -> [Self] {
        guard let releases = try? await NativeReleaseFeed.load() else { return [] }
        return releases.prefix(limit).map(Self.init)
    }
}
