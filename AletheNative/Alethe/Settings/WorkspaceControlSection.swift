import AletheModel
import SwiftUI

struct WorkspaceControlSection: View {
    @Binding var settings: OrchestrationPreferences

    var body: some View {
        Section {
            Toggle(isOn: Binding {
                settings.workspaceControl == true
            } set: { isOn in
                settings.workspaceControl = isOn ? true : nil
            }) {
                Text("settings.orchestration.workspaceControl")
                Text("settings.orchestration.workspaceControl.detail")
            }
            .accessibilityIdentifier("settings.orchestration.workspaceControl")
            TrustedFoldersRows(folders: $settings.trustedFolders)
        } header: { Text("settings.orchestration.workspaceControl.header") }
        WorkersOnScreenSection()
    }
}
