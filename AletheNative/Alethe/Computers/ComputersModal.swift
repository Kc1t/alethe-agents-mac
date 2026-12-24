import AletheDesign
import AletheRemote
import SwiftUI

struct ComputersModal: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modalsM2Close) private var closeOverlay
    @Environment(\.dismiss) private var dismiss
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    private var controller: LinkedComputersController { environment.remoteControl.computers }

    var body: some View {
        GitWebModal(close: close) {
            Text("computers.title")
        } content: {
            VStack(alignment: .leading, spacing: metrics.size(20)) {
                Text("computers.about").font(metrics.font(size: 11)).foregroundStyle(theme[.fgMuted])
                if let desk = controller.desk {
                    ComputersRequests(desk: desk).disabled(controller.isLinking)
                }
                if let error = controller.linkError {
                    Text(verbatim: error).foregroundStyle(theme[.statusStopped])
                }
                ComputersBoard(controller: controller).disabled(controller.isLinking)
                ComputersConnectionOptions(controller: controller)
                ComputersWorkHereSettings()
            }
        } footer: {
            Spacer()
            Button("computers.dismiss", action: close).buttonStyle(AletheButtonStyle(.secondary))
        }
        .accessibilityIdentifier("computers.modal")
        .task {
            while !Task.isCancelled {
                await controller.refreshStatuses()
                do { try await Task.sleep(for: .seconds(10)) } catch { return }
            }
        }
        .onAppear { controller.setScreen(.open) }
        .onDisappear { controller.setScreen(.closed) }
    }

    private func close() {
        if let closeOverlay { closeOverlay() } else { dismiss() }
    }
}
