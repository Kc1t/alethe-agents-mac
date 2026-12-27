import AletheDesign
import SwiftUI

struct NewTerminalModeField: View {
    @Binding var mode: NewTerminalSheet.SessionMode
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(7)) {
            Text("newTerminal.mode").font(metrics.font(size: 12)).foregroundStyle(theme[.fgMuted])
            NewTerminalRowSelect(selection: $mode, options: [.chat, .terminal],
                title: { String(localized: $0 == .chat ? "newTerminal.web.chat" : "newTerminal.mode.terminal") },
                detail: {
                    String(localized: $0 == .chat ? "newTerminal.web.chatDetail" : "newTerminal.mode.terminal.detail")
                },
                side: {
                    String(localized: $0 == .chat ? "newTerminal.web.chatSide" : "newTerminal.web.terminalSide")
                },
                autofocus: true,
                icon: { WebIcon($0 == .chat ? "bubble.left" : "terminal").webProfileSized(15) })
            .accessibilityIdentifier("newTerminal.mode")
        }
    }
}

struct NewTerminalOrchestrationField: View {
    @Binding var on: Bool
    @Binding var board: Bool
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var hovering = false

    private var radius: CGFloat { metrics.size(metrics.style == .clean ? 4 : 12) }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(14)) {
            Button { on.toggle() } label: { row }
                .buttonStyle(.plain)
                .onHover { hovering = $0 }
                .accessibilityIdentifier("newTerminal.orchestrate")
                .accessibilityAddTraits(on ? .isSelected : [])
            if on { style }
        }
    }

    private var row: some View {
        HStack(spacing: metrics.size(11)) {
            WebIcon("point.3.connected.trianglepath.dotted").webProfileSized(16)
                .foregroundStyle(theme[on ? .fg : .fgMuted])
                .frame(width: metrics.size(26), height: metrics.size(26))
            VStack(alignment: .leading, spacing: metrics.size(3)) {
                Text("newTerminal.web.orchestrate").font(metrics.font(size: 12, weight: .semibold))
                Text("newTerminal.web.orchestrateDetail")
                    .font(metrics.font(size: 10)).foregroundStyle(theme[.fgMuted])
            }
            Spacer(minLength: 0)
            Text(on ? "newTerminal.web.orchestrateYes" : "newTerminal.web.orchestrateNo")
                .textCase(.uppercase)
                .font(metrics.font(size: 9, weight: .bold)).tracking(metrics.size(0.45))
                .foregroundStyle(theme[on ? .fg : .fgFaint])
                .padding(.horizontal, metrics.size(7)).padding(.vertical, metrics.size(3))
                .background(theme[.panel], in: Capsule())
        }
        .padding(.horizontal, metrics.size(12)).padding(.vertical, metrics.size(9))
        .frame(minHeight: metrics.size(52))
        .contentShape(Rectangle())
        .background(theme[on || hovering ? .panelHover : .bgElevated], in: RoundedRectangle(cornerRadius: radius))
        .overlay(RoundedRectangle(cornerRadius: radius)
            .strokeBorder(theme[on || hovering ? .borderStrong : .border], lineWidth: metrics.size(1)))
    }

    private var style: some View {
        VStack(alignment: .leading, spacing: metrics.size(7)) {
            Text("newTerminal.web.orchestrationStyle").font(metrics.font(size: 12)).foregroundStyle(theme[.fgMuted])
            NewTerminalRowSelect(selection: $board, options: [false, true],
                title: { String(localized: $0 ? "newTerminal.web.styleBoard" : "newTerminal.web.styleMinimal") },
                detail: {
                    String(localized: $0 ? "newTerminal.web.styleBoardDetail" : "newTerminal.web.styleMinimalDetail")
                },
                side: {
                    String(localized: $0 ? "newTerminal.web.styleBoardSide" : "newTerminal.web.styleMinimalSide")
                },
                icon: {
                    WebIcon($0 ? "rectangle.split.2x2" : "list.bullet", lucide: $0 ? "layout-dashboard" : "rows-3")
                        .webProfileSized(15)
                })
            .accessibilityIdentifier("newTerminal.orchestrationStyle")
        }
    }
}
