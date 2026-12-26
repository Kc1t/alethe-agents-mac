import AletheDesign
import SwiftUI

struct TerminalWebOverlay: View {
    let notice: TerminalExitNotice
    let onRestart: () -> Void
    let onChooseCLI: (String) -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        VStack(spacing: metrics.size(10)) {
            Image(systemName: notice.symbol)
                .font(metrics.font(size: 24))
                .foregroundStyle(theme[.fgMuted]).opacity(0.5)
            Text(verbatim: notice.title)
                .font(metrics.font(size: 13, weight: .medium))
                .foregroundStyle(theme[.fg])
                .multilineTextAlignment(.center)
            explanation
            actions.padding(.top, metrics.size(4))
        }
        .padding(metrics.size(24))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme[.bgSunken].opacity(0.86))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("terminal.overlay")
    }

    @ViewBuilder private var explanation: some View {
        if let detail = notice.detail {
            Text(verbatim: detail)
                .font(metrics.font(size: 12))
                .foregroundStyle(theme[.fgMuted])
                .multilineTextAlignment(.center)
                .frame(maxWidth: metrics.size(460))
        }
        if let error = notice.error {
            Text(verbatim: error)
                .font(metrics.monoFont(size: 11))
                .foregroundStyle(theme[.fgMuted])
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .textSelection(.enabled)
                .frame(maxWidth: metrics.size(460))
                .accessibilityIdentifier("terminal.overlay.error")
        }
        ForEach(notice.hints, id: \.self) { hint in
            Text(verbatim: hint)
                .font(metrics.font(size: 12))
                .foregroundStyle(theme[.fgFaint])
                .multilineTextAlignment(.center)
                .frame(maxWidth: metrics.size(460))
        }
    }

    private var actions: some View {
        HStack(spacing: metrics.size(8)) {
            if let command = notice.missingCommand {
                Button("terminal.chooseCLI") { onChooseCLI(command) }
                    .buttonStyle(AletheTerminalRestartStyle())
                    .accessibilityIdentifier("terminal.chooseCLI")
            }
            Button("pane.web.restart", action: onRestart)
                .buttonStyle(AletheTerminalRestartStyle())
                .accessibilityIdentifier("terminal.restart")
        }
    }
}
