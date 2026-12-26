import AletheDesign
import AletheDocuments
import AletheOrchestrator
import SwiftUI

struct WorkerPaneFooter: View {
    let job: JobSnapshot
    @Binding var showsDiff: Bool
    let onDiff: () -> Void
    let onClose: () -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    private var finished: Bool { !job.isActive }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(.s)) {
            if finished, !showsDiff { report }
            HStack(spacing: metrics.space(.s)) {
                if job.isActive, !job.native {
                    Button("orchestrator.menuStop", systemImage: "stop.fill", role: .destructive, action: stop)
                        .help(Text("orchestrator.stopWorker"))
                        .accessibilityIdentifier("worker.stop")
                }
                if finished, job.hasDiff {
                    Button(LocalizedStringKey(showsDiff ? "workerPane.viewActivity" : "workerPane.viewDiff"),
                           systemImage: "plusminus", action: toggleDiff)
                        .accessibilityIdentifier("worker.diff")
                }
                Spacer(minLength: 0)
                if finished {
                    Button("workerPane.close", action: onClose)
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("worker.footer.close")
                }
            }
            .controlSize(.small)
        }
        .padding(.horizontal, metrics.space(.m))
        .padding(.vertical, metrics.space(.s))
        .background(theme[.bgElevated])
    }

    @ViewBuilder private var report: some View {
        let summary = job.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: metrics.space(.xs)) {
            Text("orchestrator.reportTab")
                .textCase(.uppercase)
                .font(metrics.font(.caption).weight(.medium))
                .foregroundStyle(theme[.textTertiary])
            if job.status == .failed, let outcome = job.outcome {
                Text(verbatim: outcome).font(metrics.font(.footnote)).foregroundStyle(theme[.statusOffline])
            }
            if summary.isEmpty {
                Text("orchestrator.noReport").font(metrics.font(.footnote)).foregroundStyle(theme[.textTertiary])
            } else {
                ScrollView { MarkdownBlocksView(blocks: MarkdownBlocks.parse(summary)) }
                    .frame(maxHeight: metrics.size(220))
            }
        }
    }

    private func toggleDiff() {
        showsDiff.toggle()
        if showsDiff { onDiff() }
    }

    private func stop() {
        let (service, notifier, jobID) = (environment.orchestrator, environment.notifier, job.id)
        let failed = String(localized: "orchestrator.stopFailed")
        Task {
            do {
                _ = try await service.cancel(job: jobID)
            } catch {
                let detail = (error as? OrchestratorToolError)?.message ?? error.localizedDescription
                notifier.post(title: failed, body: detail)
            }
        }
    }
}
