import AletheDesign
import AppKit
import SwiftUI

struct WebSettingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var searchTarget = ""
    @AppStorage("sidebar.web.avatarImages") private var avatars = "{}"
    @State var selection = WebSettingsCategory.account
    @State private var hovering: WebSettingsCategory?
    @State private var profileHovering = false
    @State private var closeHovering = false

    private var title: LocalizedStringKey {
        WebSettingsDestination.all.first { $0.id == selection }?.title ?? "settings.web.reference.prefs.categoryAccount"
    }

    private func selectRequestedTab() {
        if environment.settingsTab == .profiles || environment.settingsTab == .general {
            selection = .account
        } else if environment.settingsTab == .appearance || environment.settingsTab == .toolbar {
            selection = .appearance
        } else if environment.settingsTab == .agents || environment.settingsTab == .resources {
            selection = .terminal
        } else if case .features = environment.settingsTab {
            selection = .features
        } else if case .plugins = environment.settingsTab {
            selection = .plugins
        } else if case .integrations = environment.settingsTab {
            selection = .integrations
        } else if case .remote = environment.settingsTab {
            selection = .remote
        } else if case .multiagent = environment.settingsTab {
            selection = .multiagent
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let narrow = geometry.size.width / metrics.scale <= 900
            HStack(spacing: 0) {
                sidebar(narrow: narrow)
                    .frame(width: metrics.size(narrow ? 184 : 226))
                    .background(theme[.bgSunken].opacity(0.78))
                    .overlay(alignment: .trailing) { theme[.border].frame(width: metrics.size(1)) }
                VStack(spacing: 0) {
                    HStack(alignment: .top, spacing: metrics.size(20)) {
                        VStack(alignment: .leading, spacing: metrics.size(5)) {
                            Text(title).font(metrics.font(size: 18, weight: 650))
                            if let destination = WebSettingsDestination.all.first(where: { $0.id == selection }) {
                                Text(destination.detail)
                                    .font(metrics.font(size: 11))
                                    .foregroundStyle(theme[.fgMuted])
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer(minLength: 0)
                        Button { dismiss() } label: {
                            WebIcon("xmark").webProfileSized(18)
                                .font(metrics.font(size: 18))
                                .frame(width: metrics.size(32), height: metrics.size(32))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(theme[.fgMuted])
                        .background(theme[.panelHover].opacity(closeHovering ? 1 : 0), in: Circle())
                        .onHover { closeHovering = $0 }
                        .accessibilityLabel(Text("settings.web.close"))
                    }
                    .padding(.horizontal, metrics.size(24))
                    .padding(.top, metrics.size(20))
                    .padding(.bottom, metrics.size(16))
                    .frame(minHeight: metrics.size(80), alignment: .topLeading)
                    .overlay(alignment: .bottom) { theme[.border].frame(height: metrics.size(1)) }
                    Group {
                        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            page.environment(\.settingsSearchTarget, searchTarget)
                        } else {
                            searchResults
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .foregroundStyle(theme[.fg])
            .background(theme[.bgElevated])
        }
        .frame(minWidth: metrics.size(500), idealWidth: metrics.size(1180), minHeight: metrics.size(300), idealHeight: metrics.size(780))
        .background(SettingsWindowSizer(size: CGSize(width: metrics.size(1180), height: metrics.size(780))))
        .webScrollStyle()
        .onAppear(perform: selectRequestedTab)
        .onChange(of: environment.settingsTab) { _, _ in selectRequestedTab() }
    }

    private var avatar: some View {
        let images = (try? JSONDecoder().decode([String: String].self, from: Data(avatars.utf8))) ?? [:]
        let image = images[environment.profileID?.rawValue ?? "default"]
            .flatMap { Data(base64Encoded: $0) }.flatMap { NSImage(data: $0) }
        return Group {
            if let source = environment.preferences?.document.profileImageUrl, !source.isEmpty {
                SidebarCoverImage(source: source, side: 40, cornerRadius: 20) {
                    Image("DefaultProfile").resizable()
                }
            } else if let image { Image(nsImage: image).resizable() } else { Image("DefaultProfile").resizable() }
        }
    }

    private func sidebar(narrow: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                profileButton(narrow: narrow)
                HStack(spacing: metrics.size(8)) {
                    WebIcon("magnifyingglass").webProfileSized(15).font(metrics.font(size: 15))
                    TextField("settings.web.search", text: $query)
                        .textFieldStyle(.plain)
                        .font(metrics.font(size: 12))
                }
                .foregroundStyle(theme[.fgMuted])
                .padding(.horizontal, metrics.size(10))
                .frame(height: metrics.size(38))
                .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
                .overlay(RoundedRectangle(cornerRadius: metrics.radius(.md)).strokeBorder(theme[.border], lineWidth: metrics.size(1)))
                .padding(.horizontal, metrics.size(2))
                .padding(.top, metrics.size(14))
                .padding(.bottom, metrics.size(16))
                Text("settings.web.reference.prefs.settingsLabel")
                    .textCase(.uppercase)
                    .font(metrics.font(size: 10, weight: .bold))
                    .tracking(metrics.size(0.8))
                    .foregroundStyle(theme[.fgFaint])
                    .padding(.horizontal, metrics.size(9))
                    .padding(.bottom, metrics.size(6))
                destinationButtons
            }
            .buttonStyle(.plain)
            .font(metrics.font(size: 12))
            .padding(.horizontal, metrics.size(narrow ? 10 : 14))
            .padding(.vertical, metrics.size(18))
        }
    }

    private func profileButton(narrow: Bool) -> some View {
        Button {
            selection = .account
        } label: {
            HStack(spacing: metrics.size(10)) {
                avatar
                    .aspectRatio(contentMode: .fill)
                    .frame(width: metrics.size(narrow ? 34 : 40), height: metrics.size(narrow ? 34 : 40))
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(theme[.borderStrong], lineWidth: metrics.size(1)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: metrics.size(2)) {
                    Text(verbatim: environment.webDisplayName)
                        .font(metrics.font(size: 13, weight: .bold))
                        .lineLimit(1)
                    Text("settings.web.reference.prefs.editProfile")
                        .font(metrics.font(size: 11))
                        .foregroundStyle(theme[.fgMuted])
                }
                Spacer(minLength: 0)
                if !narrow { WebIcon("chevron.right").webProfileSized(14).font(metrics.font(size: 14)) }
            }
            .padding(metrics.size(8))
        }
        .buttonStyle(.plain)
        .background(theme[.panelHover].opacity(profileHovering ? 1 : 0), in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
        .onHover { profileHovering = $0 }
    }

    private var destinationButtons: some View {
        ForEach(WebSettingsDestination.all) { destination in
            Button {
                selection = destination.id
                query = ""
                searchTarget = ""
            } label: {
                HStack(spacing: metrics.size(10)) {
                    WebIcon(destination.symbol, lucide: destination.lucide).webProfileSized(16)
                        .font(metrics.font(size: 16))
                        .frame(width: metrics.size(16))
                    Text(destination.title).font(metrics.font(size: 12, weight: .semibold)).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, metrics.size(10))
                .padding(.vertical, metrics.size(6))
                .frame(minHeight: metrics.size(32))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings.web.category.\(destination.id.rawValue)")
            .foregroundStyle(theme[destination.id == selection || hovering == destination.id ? .fg : .fgMuted])
            .background(theme[destination.id == selection ? .bgSunken
                : .panelHover].opacity(destination.id == selection || hovering == destination.id ? 1 : 0),
                in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
            .onHover { hovering = $0 ? destination.id : nil }
            .overlay(RoundedRectangle(cornerRadius: metrics.radius(.md))
                .strokeBorder(theme[.borderStrong].opacity(destination.id == selection ? 1 : 0), lineWidth: metrics.size(1)))
            .padding(.bottom, metrics.size(3))
        }
    }

    private var searchResults: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: metrics.size(8)) {
                let results = SettingsSearchEntry.all.filter { $0.matches(query) }
                if results.isEmpty { Text("settings.search.empty").foregroundStyle(theme[.fgMuted]) }
                ForEach(results) { result in
                    Button {
                        guard let category = WebSettingsCategory(rawValue: result.category) else { return }
                        searchTarget = result.target
                        let storageKey = (environment.profileID?.rawValue ?? "default") + ":" + result.target
                        let stored = UserDefaults.standard.string(forKey: "settings.web.collapsedSections") ?? "{}"
                        var values = (try? JSONDecoder().decode([String: Bool].self, from: Data(stored.utf8))) ?? [:]
                        values[storageKey] = false
                        if let data = try? JSONEncoder().encode(values), let value = String(data: data, encoding: .utf8) {
                            UserDefaults.standard.set(value, forKey: "settings.web.collapsedSections")
                        }
                        selection = category
                        query = ""
                    } label: {
                        VStack(alignment: .leading, spacing: metrics.size(4)) {
                            Text(LocalizedStringKey(result.label)).font(metrics.font(size: 12, weight: .semibold))
                            Text(LocalizedStringKey(result.detail)).font(metrics.font(size: 11)).foregroundStyle(theme[.fgMuted])
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(metrics.size(12))
                        .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
                        .overlay(RoundedRectangle(cornerRadius: metrics.radius(.md)).strokeBorder(theme[.border],
                            lineWidth: metrics.size(1)))
                    }.buttonStyle(.plain)
                }
            }.padding(metrics.size(24))
        }
    }
}
