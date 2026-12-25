import AletheDesign
import SwiftUI

struct ComputersSidebar: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    private var controller: LinkedComputersController { environment.remoteControl.computers }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(12)) {
            if controller.computers.isEmpty {
                Text("computers.noneLinked").foregroundStyle(theme[.fgMuted])
            }
            ForEach(controller.computers) { computer in
                HStack {
                    Text(verbatim: computer.name).lineLimit(1)
                    Spacer()
                    Text(verbatim: ComputersText.status(controller.statuses[computer.id]))
                        .foregroundStyle(theme[.fgMuted])
                }
            }
            Button(controller.computers.isEmpty ? "computers.link" : "computers.open") {
                environment.openComputers()
            }.buttonStyle(AletheButtonStyle(.secondary))
            Spacer()
        }
        .padding(metrics.size(16)).font(metrics.font(size: 11))
        .task {
            while !Task.isCancelled {
                await controller.refreshStatuses()
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
            }
        }
    }
}
