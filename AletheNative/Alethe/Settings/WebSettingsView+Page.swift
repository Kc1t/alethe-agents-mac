import AletheDesign
import SwiftUI

extension WebSettingsView {
    @ViewBuilder var page: some View {
        if case .account = selection {
            WebAccountSettings()
        } else if case .organization = selection {
            WebOrganizationSettings()
        } else if case .appearance = selection {
            AppearanceSettings()
        } else if case .remote = selection {
            RemoteSettings()
        } else if case .features = selection {
            FeatureSettings()
        } else if case .aiMemory = selection {
            WebAiMemorySettings { selection = .features }
        } else if case .plugins = selection {
            PluginSettings()
        } else if case .terminal = selection {
            WebTerminalSettings()
        } else if case .integrations = selection {
            IntegrationsSettings()
        } else if case .orchestration = selection {
            OrchestrationSettings()
        } else if case .playbooks = selection {
            SettingsPageForm("playbooks") { PlaybooksSettingsSection() }
        } else if case .multiagent = selection {
            MultiagentSettings()
        } else if case .tutorials = selection {
            SettingsPageForm("tutorials") { TutorialsSection() }
        } else if case .about = selection {
            WebAboutSettings()
        }
    }
}
