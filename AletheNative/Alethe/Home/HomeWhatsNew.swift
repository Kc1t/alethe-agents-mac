import AletheDesign
import SwiftUI

struct BundledRelease {
    let version: String
    let notes: [LocalizedStringKey]

    @MainActor static var current: Self {
        Self(version: SidebarNativeRelease.installedVersion, notes: [
            "whatsNew.current.home", "whatsNew.current.sidebar", "whatsNew.current.chat",
            "whatsNew.current.session",
            "whatsNew.current.menus", "whatsNew.current.preferences",
            "whatsNew.current.handoff", "whatsNew.current.mcp",
        ])
    }
}

struct HomeWhatsNew: View {
    private static let limit = 4
    private let release = BundledRelease.current
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var moreHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(12)) {
            HStack {
                HomeSectionHeader(title: "home.whatsNew")
                Spacer(minLength: 0)
                Button("home.whatsNew.all", action: openAll)
                    .buttonStyle(HomeSectionActionStyle())
                    .accessibilityIdentifier("home.whatsNew.all")
            }
            card
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.whatsNew")
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "v\(release.version)")
                .font(metrics.monoFont(size: 12, weight: .semibold)).foregroundStyle(theme[.fg])
                .padding(.horizontal, metrics.size(14)).padding(.vertical, metrics.size(10))
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .bottom) { theme[.border].frame(height: metrics.size(1)) }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(release.notes.prefix(Self.limit).enumerated()), id: \.offset) { _, note in
                    HStack(alignment: .top, spacing: metrics.size(9)) {
                        Circle().fill(theme[.textQuaternary])
                            .frame(width: metrics.size(4), height: metrics.size(4))
                            .padding(.top, metrics.size(7))
                        Text(note).font(metrics.font(size: 12)).foregroundStyle(theme[.textSecondary])
                            .lineSpacing(metrics.size(3)).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, metrics.size(15)).padding(.vertical, metrics.size(6))
                }
            }
            .padding(.vertical, metrics.size(4))
            if release.notes.count > Self.limit { more }
        }
        .background(theme[.bgSunken])
        .clipShape(RoundedRectangle(cornerRadius: metrics.radius(.lg)))
        .overlay(RoundedRectangle(cornerRadius: metrics.radius(.lg))
            .strokeBorder(theme[.border], lineWidth: metrics.size(1)))
    }

    private var more: some View {
        Button(action: openAll) {
            Text(verbatim: String(format: String(localized: "home.whatsNew.more"), release.notes.count - Self.limit))
                .font(metrics.monoFont(size: 10))
                .foregroundStyle(theme[moreHovered ? .fg : .textTertiary])
                .padding(.horizontal, metrics.size(14)).padding(.vertical, metrics.size(9))
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(moreHovered ? theme[.bgElevated] : .clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { moreHovered = $0 }
        .overlay(alignment: .top) { theme[.border].frame(height: metrics.size(1)) }
        .accessibilityIdentifier("home.whatsNew.more")
    }

    private func openAll() { NotificationCenter.default.post(name: .aletheOpenTitleBarNews, object: nil) }
}
