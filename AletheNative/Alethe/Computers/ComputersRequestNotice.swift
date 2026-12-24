import AletheDesign
import SwiftUI

struct ComputersRequestNotice: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        let controller = environment.remoteControl.computers
        if controller.pluginEnabled, controller.screen == .closed,
           let request = controller.desk?.incoming, request.progress == .comparing {
            VStack(alignment: .leading, spacing: metrics.size(12)) {
                Text(verbatim: .computerText("computers.incomingTitle", name: request.name))
                    .font(metrics.font(size: 12, weight: 600))
                HStack {
                    Button("computers.refuse") { controller.desk?.refuseIncoming() }
                    Button("computers.see") { environment.openComputers() }
                        .buttonStyle(AletheButtonStyle(.primary))
                }
            }
            .padding(metrics.size(16)).frame(maxWidth: metrics.size(340))
            .background(theme[.bgElevated], in: RoundedRectangle(cornerRadius: metrics.size(8)))
            .overlay(RoundedRectangle(cornerRadius: metrics.size(8)).stroke(theme[.border], lineWidth: metrics.size(1)))
            .padding(metrics.size(20))
            .accessibilityIdentifier("computers.requestNotice")
        }
    }
}
