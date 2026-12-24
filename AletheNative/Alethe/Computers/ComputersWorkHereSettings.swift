import AletheDesign
import SwiftUI

struct ComputersWorkHereSettings: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        ComputersBox {
            Toggle(isOn: allowsControl) {
                VStack(alignment: .leading, spacing: metrics.size(5)) {
                    Text("computers.allow").font(metrics.font(size: 12, weight: 600))
                    Text("computers.allowHint").font(metrics.font(size: 11)).foregroundStyle(theme[.fgMuted])
                }
            }.toggleStyle(.switch).tint(theme[.accent])
            if allowsControl.wrappedValue {
                Divider().overlay(theme[.borderSubtle])
                VStack(alignment: .leading, spacing: metrics.size(8)) {
                    TrustedFoldersRows(folders: folders)
                }.font(metrics.font(size: 11))
            }
        }
    }

    private var allowsControl: Binding<Bool> {
        Binding {
            environment.preferences?.document.remoteSettings.allowComputerControl == true
        } set: { enabled in
            environment.preferences?.update {
                var remote = $0.remoteSettings
                remote.allowComputerControl = enabled
                $0.remote = remote
            }
            environment.remoteControl.linkedComputersChanged()
        }
    }

    private var folders: Binding<[String]?> {
        Binding {
            environment.preferences?.document.orchestration?.trustedFolders
        } set: { folders in
            environment.preferences?.update {
                var orchestration = $0.orchestration ?? .init()
                orchestration.trustedFolders = folders
                $0.orchestration = orchestration
            }
        }
    }
}
