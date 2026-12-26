import AletheDesign
import AletheModel
import SwiftUI

struct AppearancePreviewSection: View {
    @Environment(AppEnvironment.self) private var environment

    private var themeID: String { environment.preferences?.document.themeID ?? PreferencesDocument.defaultThemeID }

    var body: some View {
        Section {
            AppearancePreviewView(themeID: themeID)
                .settingsRowSurface(.standalone)
        }
    }
}

struct AppearancePreviewView: View {
    let themeID: String
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @State private var model: AppearancePreviewModel?

    private var theme: Theme {
        environment.themeCatalog.resolved(id: themeID).styled(environment.visualStyle)
    }

    private var palette: TerminalPalette {
        let terminal = environment.preferences?.document.terminalTheme.flatMap { $0.isEmpty ? nil : $0 } ?? themeID
        return environment.themeCatalog.resolved(id: terminal).terminal
    }

    var body: some View {
        let preview = model ?? .sample
        VStack(alignment: .leading, spacing: metrics.size(4)) {
            frame(preview)
                .environment(\.theme, theme)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("settings.web.reference.prefs.appearancePreviewLabel"))
                .accessibilityIdentifier("settings.appearancePreview")
            Text("settings.web.reference.prefs.appearancePreviewHint")
                .font(metrics.font(size: 10))
                .foregroundStyle(environment.theme[.fgFaint])
        }
        .onAppear {
            model = environment.workspace?.document.appearancePreview(hidingGroups: environment.archivedSidebarGroups)
        }
    }

    private func frame(_ preview: AppearancePreviewModel) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: metrics.size(6)) {
                ForEach(Array(preview.tabs.enumerated()), id: \.element.id) { index, tab in
                    HStack(spacing: metrics.size(4)) {
                        Circle().fill(theme[tab.color?.token ?? .fgFaint])
                    .frame(width: metrics.size(6), height: metrics.size(6))
                        Text(verbatim: tab.name).lineLimit(1)
                    }
                    .font(metrics.font(size: 10, weight: index == 0 ? .semibold : .regular))
                    .foregroundStyle(theme[index == 0 ? .fg : .fgMuted])
                    .padding(.horizontal, metrics.size(6)).padding(.vertical, metrics.size(3))
                    .background(theme[index == 0 ? .bgSunken : .bgElevated],
                                in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
                }
                Spacer(minLength: 0)
            }
            .padding(metrics.size(6))
            .background(theme[.bgElevated])
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: metrics.size(3)) {
                    ForEach(preview.rows) { row in rowView(row) }
                    Spacer(minLength: 0)
                }
                .padding(metrics.size(6))
                .frame(width: metrics.size(150), alignment: .leading)
                .background(theme[.bg])
                pane(preview)
            }
        }
        .frame(height: metrics.size(190))
        .clipShape(RoundedRectangle(cornerRadius: metrics.radius(.md)))
        .overlay(RoundedRectangle(cornerRadius: metrics.radius(.md)).strokeBorder(theme[.border]))
    }

    private func rowView(_ row: AppearancePreviewRow) -> some View {
        HStack(spacing: metrics.size(4)) {
            if row.kind == .session, let agent = row.agent {
                AgentLogo(agent: agent, size: 11)
            } else {
                Image(systemName: row.kind == .group ? "square.stack" : "folder")
                    .font(metrics.font(size: 10))
                    .foregroundStyle(theme[row.color?.token ?? .fgMuted])
            }
            Text(verbatim: row.name).lineLimit(1)
        }
        .font(metrics.font(size: 10, weight: row.kind == .group ? .semibold : .regular))
        .foregroundStyle(theme[row.kind == .session ? .fgMuted : .fg])
        .padding(.leading, metrics.size(CGFloat(row.depth) * 10))
    }

    private func pane(_ preview: AppearancePreviewModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: metrics.size(4)) {
                if let agent = preview.focus?.agent { AgentLogo(agent: agent, size: 11) }
                Text(verbatim: preview.focus?.session ?? preview.tabs.first?.name ?? "").lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "ellipsis")
            }
            .font(metrics.font(size: 10))
            .foregroundStyle(theme[.fgMuted])
            .padding(metrics.size(6))
            .background(theme[.shapeTabsLaneBg])
            terminalText(project: preview.focus?.project ?? "~")
                .padding(metrics.size(8))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(palette.background.color)
        }
        .padding(metrics.size(6))
        .background(theme[.bgSunken])
    }

    private func ansi(_ index: Int) -> Color {
        palette.ansi.indices.contains(index) ? palette.ansi[index].color : palette.foreground.color
    }

    private func terminalText(project: String) -> some View {
        VStack(alignment: .leading, spacing: metrics.size(2)) {
            Text(verbatim: "\(project) ❯").foregroundStyle(ansi(4)) + Text(verbatim: " npm test")
            Text(verbatim: " ✓").foregroundStyle(ansi(2)) + Text(verbatim: " 256 files · 1914 tests ")
                + Text(verbatim: "14.2s").foregroundStyle(ansi(8))
            Text(verbatim: " ✓").foregroundStyle(ansi(2)) + Text(verbatim: " src/lib/sidebarOrder.test.ts (6)")
            Text(verbatim: " ")
            Text(verbatim: "Edit").foregroundStyle(ansi(5)) + Text(verbatim: " src/App.tsx ")
                + Text(verbatim: "+12").foregroundStyle(ansi(2)) + Text(verbatim: " -48").foregroundStyle(ansi(1))
            Text(verbatim: "warn").foregroundStyle(ansi(3)) + Text(verbatim: " 'useMemo' is declared but never used")
            Text(verbatim: "›").foregroundStyle(ansi(6)) + Text(verbatim: " ready in 412 ms")
        }
        .font(metrics.monoFont(size: 10, weight: .regular))
        .foregroundStyle(palette.foreground.color)
    }
}
