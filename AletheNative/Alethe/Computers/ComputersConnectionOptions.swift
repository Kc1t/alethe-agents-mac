import AletheDesign
import AletheRemote
import SwiftUI

struct ComputersConnectionOptions: View {
    let controller: LinkedComputersController
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var pasted = ""

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(12)) {
            Text("computers.nearby").font(metrics.font(size: 12, weight: 600))
            let peers = controller.desk?.nearby ?? []
            if peers.isEmpty {
                Text(emptyMessage).font(metrics.font(size: 11)).foregroundStyle(theme[.fgMuted])
            }
            if !peers.isEmpty { ComputersBox { ForEach(peers, content: row) } }
            DisclosureGroup("computers.byLink") {
                VStack(alignment: .leading, spacing: metrics.size(8)) {
                    Text("computers.byLinkHelp").font(metrics.font(size: 11)).foregroundStyle(theme[.fgMuted])
                    HStack {
                        TextField("computers.linkField", text: $pasted).textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()
                            .onSubmit(connect)
                        Button("computers.connect", action: connect)
                            .disabled(pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                      || controller.isLinking)
                    }
                }.padding(.top, metrics.size(8))
            }
        }
    }

    private func row(_ peer: NearbyComputer) -> some View {
        HStack(spacing: metrics.size(8)) {
            Text(verbatim: peer.name).foregroundStyle(theme[.fg]).lineLimit(1)
            Text(verbatim: ComputersText.platform(peer.platform)).foregroundStyle(theme[.fgMuted])
            Spacer()
            Button(controller.isLinking ? "computers.asking" : "computers.ask") {
                Task { await controller.link(peer) }
            }
            .buttonStyle(AletheButtonStyle(.primary))
            .accessibilityLabel(Text(verbatim: .computerText("computers.askOne", name: peer.name)))
            .disabled(controller.isLinking || controller.desk?.incoming != nil || controller.desk?.outgoing != nil)
        }.font(metrics.font(size: 12))
    }

    private var emptyMessage: LocalizedStringKey {
        if environment.preferences?.document.remoteSettings.useTailscale == true { return "computers.nearbyTailscale" }
        if controller.desk?.networkError != nil { return "computers.nearbyBlocked" }
        if controller.localAddress == nil { return "computers.nearbyNone" }
        return "computers.nearbyEmpty"
    }

    private func connect() {
        let text = pasted
        Task { if await controller.link(text) { pasted = "" } }
    }
}
