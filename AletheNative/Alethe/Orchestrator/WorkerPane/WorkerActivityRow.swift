import AletheDesign
import AletheDocuments
import AletheOrchestrator
import SwiftUI

enum WorkerActivityStyle {
    private static let kindSymbols: [WorkerActivityItem.Kind: String] = [
        .reasoning: "brain", .tool: "wrench.and.screwdriver", .plan: "checklist", .error: "exclamationmark.triangle",
        .file: "doc.text", .status: "info.circle",
    ]

    private static let stateSymbols: [WorkerActivityItem.State: String] = [
        .running: "circle.dotted", .done: "checkmark", .failed: "xmark.circle",
    ]

    private static let stateTokens: [WorkerActivityItem.State: ThemeToken] = [
        .running: .statusWorking, .failed: .statusOffline,
    ]

    static func symbol(for kind: WorkerActivityItem.Kind) -> String { kindSymbols[kind] ?? "info.circle" }

    static func symbol(for state: WorkerActivityItem.State?) -> String {
        state.flatMap { stateSymbols[$0] } ?? "circle"
    }

    static func token(for item: WorkerActivityItem) -> ThemeToken {
        if item.kind == .error { return .statusOffline }
        return item.state.flatMap { stateTokens[$0] } ?? .textTertiary
    }

    private static let commandStates: [WorkerActivityItem.State: String] = [
        .running: "workerPane.commandRunning", .done: "workerPane.commandDone", .failed: "workerPane.commandFailed",
    ]

    static func commandState(_ state: WorkerActivityItem.State?) -> LocalizedStringKey? {
        state.flatMap { commandStates[$0] }.map { LocalizedStringKey($0) }
    }
}

struct WorkerActivityRow: View {
    let item: WorkerActivityItem
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: metrics.space(.s)) {
            icon.frame(width: metrics.size(14))
            content.frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("worker.activity.\(item.kind.rawValue)")
    }

    @ViewBuilder private var icon: some View {
        if item.kind == .message {
            Color.clear.frame(height: 1)
        } else {
            let symbol = item.kind == .command
                ? WorkerActivityStyle.symbol(for: item.state) : WorkerActivityStyle.symbol(for: item.kind)
            Image(systemName: symbol)
                .font(metrics.font(.caption))
                .foregroundStyle(theme[WorkerActivityStyle.token(for: item)])
                .help(item.kind == .reasoning ? Text("workerPane.reasoningTitle") : Text(verbatim: ""))
        }
    }

    @ViewBuilder private var content: some View {
        if item.kind == .command {
            WorkerCommandRow(item: item)
        } else if item.kind == .message {
            MarkdownBlocksView(blocks: MarkdownBlocks.parse(item.text))
        } else {
            VStack(alignment: .leading, spacing: metrics.space(.xxs)) {
                Text(verbatim: item.text)
                    .font(metrics.font(.footnote))
                    .foregroundStyle(theme[item.kind == .error ? .statusOffline : .textSecondary])
                    .textSelection(.enabled)
                if let detail = item.detail {
                    Text(verbatim: detail)
                        .font(metrics.font(.caption).monospaced())
                        .foregroundStyle(theme[.textTertiary])
                        .lineLimit(item.kind == .file ? nil : 6)
                        .textSelection(.enabled)
                }
            }
        }
    }
}

struct WorkerCommandRow: View {
    let item: WorkerActivityItem
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var open = false

    private var output: String { item.detail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(.xxs)) {
            Button { open.toggle() } label: {
                HStack(spacing: metrics.space(.xs)) {
                    Text(verbatim: "$").foregroundStyle(theme[.textTertiary])
                    Text(verbatim: item.text).foregroundStyle(theme[.textPrimary]).lineLimit(open ? nil : 1)
                    if let code = item.exitCode {
                        Text(verbatim: String(format: String(localized: "workerPane.exitCode"), code))
                            .foregroundStyle(theme[code == 0 ? .textTertiary : .statusOffline])
                    }
                    if !output.isEmpty { Image(systemName: open ? "chevron.down" : "chevron.right") }
                }
                .font(metrics.font(.footnote).monospaced())
            }
            .buttonStyle(.plain)
            .disabled(output.isEmpty)
            .help(output.isEmpty ? Text(verbatim: item.text)
                : Text(open ? "workerPane.hideOutput" : "workerPane.showOutput"))
            .accessibilityValue(WorkerActivityStyle.commandState(item.state).map { Text($0) } ?? Text(verbatim: ""))
            if open, !output.isEmpty {
                Text(verbatim: output)
                    .font(metrics.font(.caption).monospaced())
                    .foregroundStyle(theme[.textSecondary])
                    .textSelection(.enabled)
                    .padding(metrics.space(.s))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme[.bg], in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
            }
        }
    }
}
