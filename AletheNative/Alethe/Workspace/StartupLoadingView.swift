import AletheDesign
import SwiftUI

struct StartupLoadingView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        StartupWaveView(look: StartupWaveLook(theme: theme, metrics: metrics),
                        isWaiting: { [weak environment] in environment?.startupFinished == false })
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme[.bg].ignoresSafeArea())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("loading.initializing"))
            .accessibilityIdentifier("startup.loading")
    }
}
