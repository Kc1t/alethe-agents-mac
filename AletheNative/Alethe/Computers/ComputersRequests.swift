import AletheDesign
import AletheRemote
import SwiftUI

struct ComputersRequests: View {
    let desk: ComputerDesk
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(12)) {
            if let incoming = desk.incoming {
                card(title: .computerText("computers.incomingTitle", name: incoming.name), request: incoming) {
                    Text(verbatim: .computerText(
                        incoming.progress == .waiting ? "computers.incomingWaiting" : "computers.incomingHint",
                        name: incoming.name
                    ))
                    HStack {
                        Button(incoming.progress == .waiting ? "computers.cancel" : "computers.refuse") {
                            desk.refuseIncoming()
                        }
                        if incoming.progress == .comparing {
                            Button("computers.accept") { Task { await desk.acceptIncoming() } }
                                .buttonStyle(AletheButtonStyle(.primary))
                        }
                    }
                }
            }
            if let outgoing = desk.outgoing { outgoingCard(outgoing) }
        }
    }

    private func outgoingCard(_ request: ComputerLinkRequest) -> some View {
        let comparing = request.progress == .comparing
        let open = comparing || request.progress == .waiting
        return card(title: open ? .computerText("computers.compareTitle", name: request.name)
                    : ComputersText.outcome(request), request: open ? request : nil) {
            if open {
                Text(verbatim: .computerText(comparing ? "computers.compareHint" : "computers.waiting",
                                             name: request.name))
            }
            HStack {
                Button(open ? "computers.cancel" : "computers.dismiss") { Task { await desk.cancelOutgoing() } }
                if comparing {
                    Button("computers.same") { desk.confirmOutgoing() }.buttonStyle(AletheButtonStyle(.primary))
                }
            }
        }
    }

    private func card<Content: View>(
        title: String, request: ComputerLinkRequest?, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: metrics.size(12)) {
            Text(verbatim: title).font(metrics.font(size: 13, weight: 600))
            if let request {
                Text(verbatim: request.code.map(String.init).joined(separator: " "))
                    .font(metrics.monoFont(size: 30)).foregroundStyle(theme[.accent])
                    .accessibilityLabel(Text(verbatim: request.code))
            }
            content()
        }
        .font(metrics.font(size: 11)).foregroundStyle(theme[.fgMuted])
        .padding(metrics.size(16)).frame(maxWidth: .infinity, alignment: .leading)
        .background(theme[.bgElevated], in: RoundedRectangle(cornerRadius: metrics.size(8)))
    }
}
