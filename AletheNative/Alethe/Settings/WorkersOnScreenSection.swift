import AletheDesign
import AletheModel
import SwiftUI

struct WorkersOnScreenSection: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics

    var body: some View {
        if metrics.isWebInterface { section }
    }

    private var section: some View {
        Section {
            Toggle(isOn: Binding {
                environment.preferences?.document.workersOnScreen == true
            } set: { isOn in
                environment.preferences?.update { $0.workersOnScreen = isOn }
            }) {
                Text("settings.orchestration.orchestrationWorkersOnScreen")
                Text("settings.orchestration.orchestrationWorkersOnScreenHint")
            }
            .accessibilityIdentifier("settings.orchestration.workersOnScreen")
        }
    }
}
