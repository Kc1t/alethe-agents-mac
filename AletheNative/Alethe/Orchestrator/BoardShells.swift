import AletheDesign
import AletheOrchestrator
import SwiftUI

struct BoardShellsOverlay: View {
    let shells: [BoardShell]
    @Environment(\.metrics) private var metrics

    var body: some View {
        if metrics.isWebInterface, !shells.isEmpty {
            ViewThatFits(in: .vertical) {
                list
                ScrollView { list }
                    .scrollIndicators(.automatic)
            }
            .frame(width: metrics.size(272))
            .frame(maxHeight: metrics.size(Self.maxHeight), alignment: .top)
            .padding(metrics.space(.m))
            .padding(.bottom, metrics.size(Self.zoomClearance))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("orchestrator.shells")
        }
    }

    private static let maxHeight: CGFloat = 520
    private static let zoomClearance: CGFloat = 44

    private var list: some View {
        VStack(alignment: .leading, spacing: metrics.space(.m)) {
            section(.attached, title: "orchestrator.shellsLabel")
            section(.detached, title: "orchestrator.shellsOrphanLabel")
        }
    }

    @ViewBuilder
    private func section(_ attachment: ShellAttachment, title: LocalizedStringKey) -> some View {
        let listed = shells.filter { $0.attachment == attachment }
        if !listed.isEmpty {
            VStack(alignment: .leading, spacing: metrics.space(.xs)) {
                BoardShellEyebrow(title: title)
                ForEach(listed) { BoardShellCard(shell: $0.shell) }
            }
        }
    }
}

private struct BoardShellEyebrow: View {
    let title: LocalizedStringKey
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        Text(title)
            .textCase(.uppercase)
            .font(metrics.font(.caption).weight(.medium))
            .foregroundStyle(theme[.textTertiary])
            .lineLimit(1)
    }
}

enum BoardShellText {
    static func status(_ shell: Shell) -> String {
        if shell.status == .running { return String(localized: "orchestrator.shell.running") }
        guard shell.status == .exited else { return String(localized: "orchestrator.shell.stopped") }
        let code = shell.exitCode.map { String($0) } ?? "—"
        return String(format: String(localized: "orchestrator.shell.exited"), code)
    }

    static func token(_ shell: Shell) -> ThemeToken {
        if shell.status == .running { return .statusWorking }
        return shell.status == .exited && shell.exitCode != 0 ? .statusOffline : .fgFaint
    }
}

private struct BoardShellCard: View {
    let shell: Shell
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var line = ""
    @State private var showsOutput = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: metrics.radius(.md))
        VStack(alignment: .leading, spacing: metrics.space(.xs)) {
            header
            Text(verbatim: shell.command)
                .font(metrics.font(.caption).monospaced())
                .foregroundStyle(theme[.textSecondary])
                .lineLimit(1)
                .truncationMode(.middle)
            if !line.isEmpty {
                Text(verbatim: line)
                    .font(metrics.font(.caption).monospaced())
                    .foregroundStyle(theme[.textTertiary])
                    .lineLimit(1)
            }
        }
        .padding(metrics.space(.m))
        .background(theme[.bgElevated], in: shape)
        .overlay { shape.strokeBorder(theme[showsOutput ? .accentBorder : .border], lineWidth: 1) }
        .contentShape(shape)
        .onTapGesture { showsOutput = true }
        .popover(isPresented: $showsOutput, arrowEdge: .leading) {
            BoardShellOutput(shell: shell)
                .environment(environment)
                .environment(\.theme, theme)
                .environment(\.metrics, metrics)
        }
        .help(Text(verbatim: shell.command))
        .task(id: BoardShellFollow(shell: shell)) {
            await BoardShellFollow.follow(shell, lines: 1, service: environment.orchestrator) { line = $0 }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("orchestrator.shell.\(shell.id)")
    }

    private var header: some View {
        HStack(spacing: metrics.space(.s)) {
            Circle().fill(theme[BoardShellText.token(shell)])
                .frame(width: metrics.size(7), height: metrics.size(7))
                .accessibilityHidden(true)
            Text(verbatim: shell.name)
                .font(metrics.font(.footnote).weight(.semibold))
                .foregroundStyle(theme[.textPrimary])
                .lineLimit(1)
            Text(verbatim: BoardShellText.status(shell))
                .font(metrics.font(.caption))
                .foregroundStyle(theme[.textTertiary])
                .lineLimit(1)
            Spacer(minLength: 0)
            BoardShellControls(shell: shell)
        }
    }
}

struct BoardShellControls: View {
    let shell: Shell
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var busy = false

    private static let labels: [ShellControl: String] = [
        .stop: "orchestrator.shell.stop", .restart: "orchestrator.shell.restart",
        .play: "orchestrator.shell.play", .remove: "orchestrator.shell.remove",
    ]
    private static let symbols: [ShellControl: String] = [
        .stop: "stop.fill", .restart: "arrow.counterclockwise", .play: "play.fill", .remove: "trash",
    ]

    var body: some View {
        HStack(spacing: metrics.space(.xxs)) {
            ForEach(BoardShells.controls(for: shell.status), id: \.self) { control in
                let label = LocalizedStringKey(Self.labels[control] ?? "orchestrator.shell.stop")
                Button { run(control) } label: {
                    Image(systemName: Self.symbols[control] ?? "stop.fill")
                        .font(metrics.font(.caption))
                        .frame(width: metrics.size(20), height: metrics.size(20))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .foregroundStyle(theme[.textSecondary])
                .disabled(busy)
                .help(Text(label))
                .accessibilityLabel(Text(label))
                .accessibilityIdentifier("orchestrator.shell.\(shell.id).\(control.rawValue)")
            }
        }
    }

    private func run(_ control: ShellControl) {
        busy = true
        let (service, notifier, id) = (environment.orchestrator, environment.notifier, shell.id)
        let failed = String(localized: "orchestrator.shell.failed")
        Task {
            do {
                try await service.control(shell: id, control)
            } catch {
                let detail = (error as? OrchestratorToolError)?.message ?? error.localizedDescription
                notifier.post(title: failed, body: detail)
            }
            busy = false
        }
    }
}
