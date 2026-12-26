import AletheDesign
import AletheDocuments
import AletheOrchestrator
import SwiftUI

struct WorkerPaneContent: View {
    static let fallbackLines = 12

    let job: JobSnapshot
    let feed: WorkerActivityFeed
    let onClose: () -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var diff: String?
    @State private var showsDiff = false
    @State private var briefOpen = false

    private var progress: WorkerPlanProgress {
        WorkerPlanProgress(plan: job.plan, items: feed.items, finished: job.status == .done)
    }

    var body: some View {
        let plan = progress
        let items = feed.shown.filter { !plan.matched.contains($0.id) }
        VStack(spacing: 0) {
            if showsDiff {
                WorkerDiffView(diff: diff)
            } else {
                if !plan.steps.isEmpty { WorkerPlanSection(progress: plan) }
                if job.isActive || !items.isEmpty {
                    WorkerFeedView(items: items, hidden: feed.hiddenCount) { brief } empty: { empty }
                } else {
                    brief.padding(.horizontal, metrics.space(.m))
                    Spacer(minLength: 0)
                }
            }
            WorkerPaneFooter(job: job, showsDiff: $showsDiff, onDiff: loadDiff, onClose: onClose)
        }
    }

    @ViewBuilder private var brief: some View {
        let spec = job.spec.trimmingCharacters(in: .whitespacesAndNewlines)
        if !spec.isEmpty {
            Button { briefOpen.toggle() } label: {
                VStack(alignment: .leading, spacing: metrics.space(.xxs)) {
                    Text("workerPane.task")
                        .textCase(.uppercase)
                        .font(metrics.font(.caption).weight(.medium))
                        .foregroundStyle(theme[.textTertiary])
                    Text(verbatim: spec)
                        .font(metrics.font(.footnote))
                        .foregroundStyle(theme[.textSecondary])
                        .lineLimit(briefOpen ? nil : 2)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("worker.brief")
        }
    }

    @ViewBuilder private var empty: some View {
        let lines = job.isActive ? WorkerPlanProgress.lastLines(job.summary, count: Self.fallbackLines) : []
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: metrics.space(.xxs)) {
                Text("workerPane.latest")
                    .font(metrics.font(.caption).weight(.medium))
                    .foregroundStyle(theme[.textTertiary])
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(verbatim: line).font(metrics.font(.footnote)).foregroundStyle(theme[.textSecondary])
                }
            }
        } else if job.isActive {
            Text(job.status == .queued ? "workerPane.waitingSlot" : "workerPane.noActivity")
                .font(metrics.font(.footnote))
                .foregroundStyle(theme[.textTertiary])
        }
    }

    private func loadDiff() {
        guard diff == nil else { return }
        let (service, jobID) = (environment.orchestrator, job.id)
        Task { diff = await service.diff(job: jobID) ?? "" }
    }
}

struct WorkerPlanSection: View {
    let progress: WorkerPlanProgress
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var open = true

    private var count: String {
        let done = progress.steps.filter { $0.state == .done }.count
        guard progress.known else {
            return String(format: String(localized: "workerPane.planSteps"), progress.steps.count)
        }
        return "\(done)/\(progress.steps.count)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(.xs)) {
            Button { open.toggle() } label: {
                HStack(spacing: metrics.space(.xs)) {
                    Image(systemName: open ? "chevron.down" : "chevron.right")
                    Text("orchestrator.planLabel")
                    Text(verbatim: count).foregroundStyle(theme[.textTertiary])
                    Spacer(minLength: 0)
                }
                .font(metrics.font(.caption).weight(.medium))
                .foregroundStyle(theme[.textSecondary])
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("worker.plan")
            if open {
                ForEach(Array(progress.steps.enumerated()), id: \.offset) { _, step in
                    Label {
                        Text(verbatim: step.text)
                    } icon: {
                        Image(systemName: WorkerActivityStyle.symbol(for: step.state))
                    }
                    .font(metrics.font(.footnote))
                    .foregroundStyle(theme[step.state == .done ? .textTertiary : .textSecondary])
                }
            }
        }
        .padding(.horizontal, metrics.space(.m))
        .padding(.vertical, metrics.space(.s))
    }
}
