import AletheDesign
import SwiftUI

enum WebSettingsCategory: String, Hashable {
    case account, organization, appearance, remote, features, aiMemory, plugins, terminal, integrations, orchestration
    case playbooks, multiagent, tutorials, about
}

struct WebSettingsDestination: Identifiable {
    let id: WebSettingsCategory
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let symbol: String
    var lucide: String?

    static var all: [Self] { [
        .init(id: .account, title: "settings.web.reference.prefs.categoryAccount",
              detail: "settings.web.reference.prefs.categoryAccountDesc", symbol: "person", lucide: "user-round"),
        .init(id: .organization, title: "settings.web.reference.prefs.categoryOrganization",
              detail: "settings.web.reference.prefs.categoryOrganizationDesc", symbol: "archivebox"),
        .init(id: .appearance, title: "settings.web.reference.prefs.categoryAppearance",
              detail: "settings.web.reference.prefs.categoryAppearanceDesc", symbol: "paintpalette"),
        .init(id: .remote, title: "settings.web.reference.prefs.categoryRemoteControl",
              detail: "settings.web.reference.prefs.categoryRemoteControlDesc", symbol: "checkmark.shield"),
        .init(id: .features, title: "settings.web.reference.prefs.features",
              detail: "settings.web.reference.prefs.featuresDesc", symbol: "square.grid.2x2", lucide: "blocks"),
        .init(id: .aiMemory, title: "settings.web.category.aiMemory",
              detail: "settings.web.category.aiMemoryDesc", symbol: "brain", lucide: "brain"),
        .init(id: .plugins, title: "settings.web.reference.prefs.categoryPlugins",
              detail: "settings.web.reference.prefs.categoryPluginsDesc", symbol: "puzzlepiece.extension"),
        .init(id: .terminal, title: "settings.web.reference.prefs.categoryTerminal",
              detail: "settings.web.reference.prefs.categoryTerminalDesc", symbol: "terminal"),
        .init(id: .integrations, title: "settings.web.reference.prefs.categoryIntegrations",
              detail: "settings.web.reference.prefs.categoryIntegrationsDesc", symbol: "powerplug"),
        .init(id: .orchestration, title: "settings.web.reference.prefs.categoryOrchestration",
              detail: "settings.web.reference.prefs.categoryOrchestrationDesc",
              symbol: "point.3.connected.trianglepath.dotted"),
        .init(id: .playbooks, title: "settings.playbooks.title",
              detail: "settings.web.category.playbooksDesc", symbol: "arrow.triangle.branch", lucide: "route"),
        .init(id: .multiagent, title: "settings.web.reference.prefs.categoryMultiagent",
              detail: "settings.web.reference.prefs.categoryMultiagentDesc", symbol: "waveform.path.ecg"),
        .init(id: .tutorials, title: "settings.web.category.tutorials",
              detail: "settings.web.category.tutorialsDesc", symbol: "play.rectangle", lucide: "monitor-play"),
        .init(id: .about, title: "settings.web.reference.prefs.categoryAbout",
              detail: "settings.web.reference.prefs.categoryAboutDesc", symbol: "info.circle"),
    ] }
}

struct WebAiMemorySettings: View {
    let openFeatures: () -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        SettingsPageForm("aiMemory") {
            Section {
                if !environment.features.isOn(.aiMemory) {
                    HStack(spacing: metrics.size(6)) {
                        Text("settings.web.aiMemory.disabled").foregroundStyle(theme[.fgMuted])
                        Button("settings.web.aiMemory.enable", action: openFeatures).buttonStyle(.link)
                    }
                    .font(metrics.font(size: 11))
                }
                AiMemoryOptions().settingsRowSurface(.standalone)
            } header: { Text("settings.web.aiMemory.service") } footer: { Text("settings.web.aiMemory.serviceDesc") }
        }
        .accessibilityIdentifier("settings.aiMemory")
    }
}
