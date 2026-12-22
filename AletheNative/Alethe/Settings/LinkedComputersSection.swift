import AletheDesign
import AletheModel
import AletheRemote
import SwiftUI

struct LinkedComputersSection: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var pasted = ""

    private var controller: RemoteControlController { environment.remoteControl }
    private var computers: LinkedComputersController { controller.computers }

    private var allowsControl: Binding<Bool> {
        Binding {
            environment.preferences?.document.remoteSettings.allowComputerControl == true
        } set: { isOn in
            environment.preferences?.update { document in
                var remote = document.remoteSettings
                remote.allowComputerControl = isOn
                document.remote = remote
            }
        }
    }

    var body: some View {
        Section {
            Toggle(isOn: allowsControl) {
                Text("settings.computers.allow")
                Text("settings.computers.allow.detail")
            }
            .accessibilityIdentifier("settings.computers.allow")
            ForEach(computers.computers) { computer in row(computer) }
            linkRow
            if let error = computers.linkError {
                Text(verbatim: error)
                    .foregroundStyle(theme[.statusStopped])
                    .accessibilityIdentifier("settings.computers.error")
            }
        } header: {
            Text("settings.computers")
        } footer: {
            Text("settings.computers.help")
                .font((metrics.isWebInterface ? metrics.font(size: 10) : metrics.font(.footnote)))
                .foregroundStyle(theme[.textSecondary])
        }
        .task(id: computers.computers) {
            while !Task.isCancelled {
                await computers.refreshStatuses()
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }

    private var linkRow: some View {
        LabeledContent {
            HStack {
                TextField("settings.computers.link", text: $pasted, prompt: Text(verbatim: "http://192.168.0.10:9340/?pair=…"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(connect)
                    .accessibilityIdentifier("settings.computers.link")
                Button("settings.computers.connect", action: connect)
                    .disabled(pasted.isEmpty || computers.isLinking)
                    .accessibilityIdentifier("settings.computers.connect")
            }
        } label: {
            Text("settings.computers.link")
        }
        .settingsRowSurface(.remote)
    }

    private func row(_ computer: LinkedComputer) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: metrics.space(.xs)) {
                Text(verbatim: computer.name).fontWeight(.semibold)
                Text(status(of: computer))
                    .font(metrics.isWebInterface ? metrics.font(size: 11) : metrics.font(.footnote))
                    .foregroundStyle(theme[.textSecondary])
            }
            Spacer()
            Button("settings.computers.remove", role: .destructive) {
                Task {
                    await computers.remove(computer)
                    controller.linkedComputersChanged()
                }
            }
            .accessibilityIdentifier("settings.computers.remove")
        }
        .accessibilityIdentifier("settings.computers.computer")
        .settingsRowSurface(.remote)
    }

    private func status(of computer: LinkedComputer) -> LocalizedStringKey {
        guard let status = computers.statuses[computer.id] else { return "settings.computers.status.checking" }
        guard status.problem == nil else { return "settings.computers.status.refused" }
        guard status.isOnline else { return "settings.computers.status.offline" }
        return status.allowsControl == true ? "settings.computers.status.ready" : "settings.computers.status.notAllowed"
    }

    private func connect() {
        let link = pasted
        Task {
            guard await computers.link(link) else { return }
            pasted = ""
            controller.linkedComputersChanged()
        }
    }
}
