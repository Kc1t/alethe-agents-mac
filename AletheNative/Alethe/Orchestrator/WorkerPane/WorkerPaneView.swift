import AletheDesign
import AletheOrchestrator
import SwiftUI

struct WorkerPaneView: View {
    let jobID: String
    let isFocused: Bool
    let onClose: () -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @State private var feed: WorkerActivityFeed

    init(jobID: String, isFocused: Bool, onClose: @escaping () -> Void) {
        self.jobID = jobID
        self.isFocused = isFocused
        self.onClose = onClose
        _feed = State(initialValue: WorkerActivityFeed(jobID: jobID))
    }

    private var job: JobSnapshot? { environment.orchestrator.snapshot.jobs.first { $0.id == jobID } }

    var body: some View {
        VStack(spacing: 0) {
            if let job {
                WorkerPaneHeader(job: job, isFocused: isFocused, onClose: onClose)
                Divider()
                WorkerPaneContent(job: job, feed: feed, onClose: onClose)
            } else {
                WorkerPaneGone(jobID: jobID, loaded: environment.orchestrator.hasSnapshot, onClose: onClose)
            }
        }
        .background(theme[.bgSunken])
        .task(id: jobID) { await feed.follow(environment.orchestrator) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pane.worker")
    }
}

extension JobSnapshot {
    static let activeStatuses: Set<JobStatus> = [.queued, .running, .blocked]

    var isActive: Bool { Self.activeStatuses.contains(status) }

    private static let statusTokens: [JobStatus: ThemeToken] = [
        .running: .statusWorking, .queued: .statusWaiting, .blocked: .statusWaiting, .failed: .statusOffline,
        .interrupted: .statusWaiting, .done: .statusActive,
    ]

    var statusToken: ThemeToken { Self.statusTokens[status] ?? .statusStopped }
}

struct WorkerPaneHeader: View {
    let job: JobSnapshot
    let isFocused: Bool
    let onClose: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    private var closeHelp: LocalizedStringKey { job.isActive ? "workerPane.closeRunning" : "workerPane.close" }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(.xs)) {
            HStack(spacing: metrics.space(.s)) {
                Image(systemName: "person.crop.square")
                    .font(metrics.font(.caption))
                    .foregroundStyle(theme[.textTertiary])
                Text(verbatim: job.agent)
                    .font(metrics.font(.footnote).weight(.medium))
                    .foregroundStyle(theme[isFocused ? .textPrimary : .textSecondary])
                    .lineLimit(1)
                Spacer(minLength: 0)
                Circle().fill(theme[job.statusToken]).frame(width: metrics.size(6), height: metrics.size(6))
                Text(job.status.title)
                    .font(metrics.font(.caption))
                    .foregroundStyle(theme[.textSecondary])
                Button(action: onClose) { Image(systemName: "xmark") }
                    .buttonStyle(.borderless)
                    .help(Text(closeHelp))
                    .accessibilityLabel(Text(closeHelp))
                    .accessibilityIdentifier("worker.close")
            }
            chips
        }
        .padding(.horizontal, metrics.space(.m))
        .padding(.vertical, metrics.space(.s))
    }

    private var chips: some View {
        HStack(spacing: metrics.space(.xs)) {
            Text(verbatim: job.id)
                .font(metrics.font(.caption).monospaced())
                .foregroundStyle(theme[.textTertiary])
            if let worktree = job.worktree {
                Label("orchestrator.isolated", systemImage: "arrow.triangle.branch")
                    .font(metrics.font(.caption))
                    .foregroundStyle(theme[.textTertiary])
                    .help(Text(verbatim: worktree))
            }
        }
    }
}

struct WorkerPaneGone: View {
    let jobID: String
    let loaded: Bool
    let onClose: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        VStack(spacing: metrics.space(.m)) {
            Text(verbatim: jobID)
                .font(metrics.font(.caption).monospaced())
                .foregroundStyle(theme[.textTertiary])
            Text(loaded ? "workerPane.notTracked" : "workerPane.connecting")
                .font(metrics.font(.body).weight(.medium))
                .foregroundStyle(theme[.textPrimary])
            if loaded {
                Text("workerPane.notTrackedBody")
                    .font(metrics.font(.footnote))
                    .foregroundStyle(theme[.textSecondary])
                    .multilineTextAlignment(.center)
            }
            Button("workerPane.close", action: onClose)
                .accessibilityIdentifier("worker.gone.close")
        }
        .padding(metrics.space(.l))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
