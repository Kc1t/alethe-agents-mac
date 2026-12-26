import AletheChat
import AletheDesign
import AppKit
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
        status == .done ? .statusActive : status == .running ? .statusWorking : .statusStopped
    }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(.xs)) {
            head
            if let error { Text(verbatim: error).foregroundStyle(theme[.statusStopped]) }
            if shell.truncated == true { Text("chat.shell.truncated").foregroundStyle(theme[.textTertiary]) }
            if let output = shell.output {
                Text(verbatim: output)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(theme[.textSecondary])
                    .textSelection(.enabled)
            } else if status != .running, error == nil {
                Text("chat.shell.noOutput").foregroundStyle(theme[.textTertiary])
            }
        }
        .font(metrics.font(.caption))
        .padding(metrics.space(.m))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme[.panel], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("chat.shell.label"))
        .accessibilityIdentifier("chat.shell")
    }

    private var head: some View {
        HStack(spacing: metrics.space(.s)) {
            Image(systemName: "terminal")
            Text(verbatim: command)
                .font(.system(.caption, design: .monospaced).weight(.medium))
                .foregroundStyle(theme[.textPrimary])
                .lineLimit(2)
            Spacer(minLength: 0)
            if status == .running { ProgressView().controlSize(.mini) }
            Text(verbatim: outcome + duration).foregroundStyle(theme[tone])
            Button { copy(command) } label: { Image(systemName: "doc.on.doc") }
                .buttonStyle(.borderless)
                .help(Text("chat.shell.copyCommand"))
                .accessibilityLabel(Text("chat.shell.copyCommand"))
            if let output = shell.output {
                Button { copy(output) } label: { Image(systemName: "doc.plaintext") }
                    .buttonStyle(.borderless)
                    .help(Text("chat.shell.copyOutput"))
                    .accessibilityLabel(Text("chat.shell.copyOutput"))
            }
        }
    }

    private var duration: String {
        guard status != .running, let milliseconds = shell.durationMs else { return "" }
        return " · " + Duration.milliseconds(milliseconds).formatted(.units(allowed: [.seconds, .milliseconds],
                                                                                  width: .narrow, maximumUnitCount: 1))
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
