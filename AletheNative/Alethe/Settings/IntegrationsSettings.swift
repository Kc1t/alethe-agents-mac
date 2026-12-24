import AletheDesign
import SwiftUI

struct IntegrationsSettings: View {
    @Environment(\.metrics) private var metrics
    @Environment(AppEnvironment.self) private var environment
    var body: some View {
        SettingsPageForm {
            UsageAccessSection()
            if metrics.isWebInterface {
                CommandLineToolSection()
                Router9SettingsSection()
                SpotifySettingsSection()
                DiscordSettingsSection()
                DictationSettingsSections(settings: environment.dictation.settings)
            } else {
                SpotifySettingsSection()
                DiscordSettingsSection()
                Router9SettingsSection()
            }
        }
        .formStyle(.grouped)
        .accessibilityIdentifier("settings.integrations")
    }
}
