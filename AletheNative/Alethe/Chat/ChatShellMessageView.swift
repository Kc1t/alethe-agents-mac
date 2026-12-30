import AletheChat
import AletheDesign
import SwiftUI

struct ChatShellMessageView: View {
    private static let errorNames: [String: String.LocalizationValue] = [
        "directory_not_found": "chat.shell.error.directoryNotFound",
        "command_too_long": "chat.shell.error.commandTooLong",
        "empty_command": "chat.shell.error.emptyCommand",
    ]

    let message: ChatUserMessage
    let shell: ChatShellRun
    let running: Bool
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatActions) private var actions
    @State private var hovering = false

    private var status: ChatShellStatus { ChatShell.settledStatus(shell, running: running) }

    private var command: String { ChatShell.command(of: message.text) }

    private var error: String? {
        guard let error = shell.error, !error.isEmpty else { return nil }
        guard let key = Self.errorNames[error] else {
            return String(format: String(localized: "chat.shell.failedToStart"), error)
        }
        return String(localized: key)
    }

    private var outcome: String {
        if status == .running { return String(localized: "chat.shell.running") }
        if status == .timedOut { return String(localized: "chat.shell.timedOut") }
        if status == .cancelled { return String(localized: "chat.shell.stopped") }
        if error != nil { return String(localized: "chat.shell.notRun") }
        return String(format: String(localized: "chat.shell.exit"), shell.exitCode.map(String.init) ?? "?")
    }

    private var tone: ThemeToken {
        status == .done ? .statusActive : status == .running ? .statusWorking : .statusOffline
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: metrics.size(6)) {
            VStack(alignment: .leading, spacing: 0) {
                head
                if let error { section(Text(verbatim: error), tone: .statusOffline) }
                if shell.truncated == true { section(Text("chat.shell.truncated"), tone: .fgFaint) }
                if let output = shell.output, !output.isEmpty {
                    ChatRule()
                    ChatClippedScroll(limit: 320) {
                        mono(Text(verbatim: output), tone: .fgMuted)
                    }
                } else if status != .running, error == nil {
                    section(Text("chat.shell.noOutput"), tone: .fgFaint)
                }
            }
            .modifier(ChatCard(radius: metrics.radius(.md), fill: .bgSunken))
            foot
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("chat.shell.label"))
        .accessibilityIdentifier("chat.shell")
    }

    @ViewBuilder private func section(_ text: Text, tone: ThemeToken) -> some View {
        ChatRule()
        mono(text, tone: tone)
    }

    private func mono(_ text: Text, tone: ThemeToken) -> some View {
        text
            .font(metrics.monoFont(size: 11.5))
            .lineSpacing(metrics.size(4))
            .foregroundStyle(theme[tone])
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, metrics.size(10))
            .padding(.vertical, metrics.size(8))
    }

    private var head: some View {
        HStack(spacing: metrics.size(8)) {
            WebIcon("terminal").webProfileSized(13).foregroundStyle(theme[.fgMuted])
            Text(verbatim: command)
                .font(metrics.monoFont(size: 12))
                .foregroundStyle(theme[.fg])
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            if status == .running { AletheActivitySpinner(.statusWorking) }
            Text(verbatim: outcome + duration)
                .font(metrics.monoFont(size: 10.5))
                .foregroundStyle(theme[tone])
        }
        .padding(.horizontal, metrics.size(10))
        .padding(.vertical, metrics.size(7))
    }

    private var foot: some View {
        HStack(spacing: metrics.size(6)) {
            HStack(spacing: metrics.size(2)) {
                ChatCopyButton(text: command, label: "chat.shell.copyCommand")
                if let output = shell.output, !output.isEmpty {
                    ChatCopyButton(text: output, label: "chat.shell.copyOutput")
                }
                if let edit = actions.edit {
                    Button { edit(message.text) } label: { WebIcon("pencil").webProfileSized(12) }
                        .buttonStyle(ChatIconButtonStyle(width: 24, height: 22, radius: 5))
                        .help(Text("chat.shell.edit"))
                        .accessibilityLabel(Text("chat.shell.edit"))
                }
            }
            .opacity(hovering ? 1 : 0)
            Text(verbatim: ChatText.stamp(message.at))
                .font(metrics.monoFont(size: 10.5))
                .foregroundStyle(theme[.textQuaternary])
        }
    }

    private var duration: String {
        guard status != .running, let milliseconds = shell.durationMs else { return "" }
        return " · " + ChatText.seconds(milliseconds)
    }
}
