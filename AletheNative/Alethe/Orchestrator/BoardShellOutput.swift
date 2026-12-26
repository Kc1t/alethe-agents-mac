import AletheDesign
import AletheOrchestrator
import SwiftUI

struct BoardShellFollow: Hashable {
    static let interval = Duration.seconds(2)

    let id: String
    let status: ShellStatus
    let startedAtMs: UInt64

    init(shell: Shell) {
        id = shell.id
        status = shell.status
        startedAtMs = shell.startedAtMs
    }

    @MainActor
    static func follow(_ shell: Shell, lines: Int, service: OrchestratorService,
                       update: (String) -> Void) async {
        while !Task.isCancelled {
            if let read = await service.shellOutput(shell.id, lines: lines) { update(read) }
            guard shell.status == .running else { return }
            try? await Task.sleep(for: interval)
        }
    }
}

struct BoardShellOutput: View {
    let shell: Shell
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var output = ""

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(.s)) {
            HStack(spacing: metrics.space(.s)) {
                Text(verbatim: shell.name)
                    .font(metrics.font(.body).weight(.semibold))
                    .foregroundStyle(theme[.textPrimary])
                    .lineLimit(1)
                Text(verbatim: BoardShellText.status(shell))
                    .font(metrics.font(.caption))
                    .foregroundStyle(theme[.textTertiary])
                Spacer(minLength: 0)
                BoardShellControls(shell: shell)
            }
            Text(verbatim: shell.command)
                .font(metrics.font(.caption).monospaced())
                .foregroundStyle(theme[.textSecondary])
                .textSelection(.enabled)
            Text(verbatim: String(format: String(localized: "orchestrator.shellCwd"), shell.cwd))
                .font(metrics.font(.caption))
                .foregroundStyle(theme[.textTertiary])
                .lineLimit(1)
                .truncationMode(.middle)
            log
        }
        .padding(metrics.space(.l))
        .frame(width: metrics.size(560))
        .task(id: BoardShellFollow(shell: shell)) {
            await BoardShellFollow.follow(shell, lines: OrchestratorShells.maxOutputLines,
                                          service: environment.orchestrator) { output = $0 }
        }
    }

    private var log: some View {
        ScrollView {
            Text(verbatim: output)
                .font(metrics.font(.caption).monospaced())
                .foregroundStyle(theme[.textPrimary])
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(metrics.space(.s))
        }
        .defaultScrollAnchor(.bottom)
        .frame(height: metrics.size(300))
        .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
        .accessibilityIdentifier("orchestrator.shell.output")
    }
}
