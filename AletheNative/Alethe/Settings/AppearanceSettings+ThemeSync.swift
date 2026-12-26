import AletheDesign
import AletheModel
import SwiftUI

struct WebThemeSyncPicker: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var systemIsDark = SystemAppearance.prefersDark
    @State private var editing: ThemeSlot = SystemAppearance.prefersDark ? .dark : .light

    private var sync: ThemeSync { environment.preferences?.document.themeSyncSettings ?? ThemeSync() }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(12)) {
            AppearancePreviewView(themeID: previewThemeID)
            HStack(spacing: metrics.size(10)) {
                ModalsM2Segments(selection: Binding { sync.followSystem } set: { setFollowing($0) },
                                 options: [(false, "settings.web.reference.prefs.themeModeFixed"),
                                           (true, "settings.web.reference.prefs.themeModeSystem")])
                    .accessibilityIdentifier("settings.themeMode")
                if sync.followSystem {
                    Text("settings.web.reference.prefs.themeSystemHint")
                        .font(metrics.font(size: 11))
                        .foregroundStyle(theme[.fgMuted])
                }
            }
            if sync.followSystem {
                HStack(spacing: metrics.size(10)) {
                    slotButton(.light)
                    slotButton(.dark)
                }
            }
            ThemeGrid(selectedID: sync.followSystem ? sync[editing] : nil, badge: otherSlotBadge, onSelect: choose)
        }
        .onReceive(SystemAppearance.changed) { _ in systemIsDark = SystemAppearance.prefersDark }
    }

    private var previewThemeID: String {
        let fixed = environment.preferences?.document.themeID ?? PreferencesDocument.defaultThemeID
        return sync.followSystem ? sync[editing] : fixed
    }

    private var otherSlotBadge: ThemeGridBadge? {
        guard sync.followSystem else { return nil }
        let other: ThemeSlot = editing == .dark ? .light : .dark
        return ThemeGridBadge(themeID: sync[other], label: label(for: other))
    }

    private func label(for slot: ThemeSlot) -> LocalizedStringKey {
        slot == .dark ? "settings.web.reference.prefs.themeSlotDark" : "settings.web.reference.prefs.themeSlotLight"
    }

    private func slotButton(_ slot: ThemeSlot) -> some View {
        let active = editing == slot
        return Button { editing = slot } label: {
            HStack(spacing: metrics.size(8)) {
                Image(systemName: slot == .dark ? "moon" : "sun.max").webProfileSized(15)
                VStack(alignment: .leading, spacing: metrics.size(1)) {
                    Text(label(for: slot)).font(metrics.font(size: 10)).foregroundStyle(theme[.fgMuted])
                    themeName(sync[slot]).font(metrics.font(size: 12, weight: .semibold))
                }
                Spacer(minLength: 0)
                if (slot == .dark) == systemIsDark {
                    Text("settings.web.reference.prefs.themeSlotNow")
                        .font(metrics.font(size: 10))
                        .foregroundStyle(theme[.accent])
                }
            }
            .padding(metrics.size(10))
            .frame(maxWidth: metrics.size(220), alignment: .leading)
            .background(theme[active ? .accentFaint : .bgSunken],
                        in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
            .overlay(RoundedRectangle(cornerRadius: metrics.radius(.md))
                .strokeBorder(theme[active ? .accent : .border], lineWidth: metrics.size(1)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("settings.themeSlot.\(slot.rawValue)")
    }

    private func themeName(_ id: String) -> Text {
        environment.themeCatalog.theme(id: id)?.localizedName ?? Text(verbatim: id)
    }

    private func setFollowing(_ follows: Bool) {
        let current = environment.theme
        environment.preferences?.update {
            var next = $0.themeSyncSettings
            next = follows ? next.following(from: current.id, isLight: current.isLight) : next
            next.followSystem = follows
            $0.themeSync = next
        }
    }

    private func choose(_ id: String) {
        guard sync.followSystem else {
            environment.preferences?.update { $0.themeID = id }
            return
        }
        let slot = editing
        environment.preferences?.update {
            var next = $0.themeSyncSettings
            next[slot] = id
            $0.themeSync = next
        }
    }
}
