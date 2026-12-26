import AletheDesign
import AletheModel
import SwiftUI

struct UIStallPill: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var watcher = UIStallWatcher()

    var body: some View {
        ZStack {
            if let stall = watcher.stall {
                Button { NotificationCenter.default.post(name: .aletheOpenTitleBarMemory, object: nil) } label: {
                    Text(verbatim: format("titlebar.stall.pill", seconds(stall)))
                        .font(metrics.monoFont(size: 11)).monospacedDigit()
                        .foregroundStyle(theme[.statusWorking])
                        .padding(.horizontal, metrics.size(8)).padding(.vertical, metrics.size(2))
                        .frame(minHeight: metrics.size(22))
                        .overlay(RoundedRectangle(cornerRadius: metrics.size(metrics.style == .clean ? 4 : 8))
                            .strokeBorder(theme[.statusWorking], lineWidth: metrics.size(1)))
                }
                .buttonStyle(.plain).fixedSize()
                .help(Text(verbatim: detail(stall)))
                .accessibilityLabel(Text(verbatim: detail(stall)))
                .accessibilityIdentifier("titlebar.uiStall")
            }
        }
        .padding(.leading, watcher.stall == nil ? -metrics.size(4) : 0)
        .task { await watcher.run(relay: environment.terminals.output) }
    }

    private func seconds(_ stall: UIStall) -> String {
        stall.duration.formatted(.number.precision(.fractionLength(1)))
    }

    private func detail(_ stall: UIStall) -> String {
        guard let flooding = stall.flooding else { return format("titlebar.stall.machine", seconds(stall)) }
        return format("titlebar.stall.flooding", seconds(stall), terminalName(flooding.tab),
                      rate(flooding.bytesPerSecond))
    }

    private func terminalName(_ tab: TabID) -> String {
        let pane = environment.workspace?.document.paneHolding(tab)?.1
        guard let item = pane?.tabs.first(where: { $0.id == tab }) else { return tab.rawValue }
        return environment.terminals.displayName(of: item)
    }

    private func rate(_ bytesPerSecond: Double) -> String {
        bytesPerSecond >= 1_000_000
            ? (bytesPerSecond / 1_000_000).formatted(.number.precision(.fractionLength(1))) + " MB"
            : "\(Int((bytesPerSecond / 1000).rounded())) KB"
    }
}
