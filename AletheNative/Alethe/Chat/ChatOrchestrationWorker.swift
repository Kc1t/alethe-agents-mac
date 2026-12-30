import AletheChat
import AletheDesign
import AletheDocuments
import AletheOrchestrator
import SwiftUI

struct ChatWorkerItem: Identifiable, Hashable {
    static var phaseKeys: [ChatWorkerPhase: String.LocalizationValue] {
        [
            .queued: "chat.orchestration.phase.queued", .running: "chat.orchestration.phase.running",
            .blocked: "chat.orchestration.phase.blocked", .done: "chat.orchestration.phase.done",
            .stopped: "chat.orchestration.phase.stopped", .failed: "chat.orchestration.phase.failed",
        ]
    }

    var id: String
    var job: JobSnapshot?
    var agent: String
    var model: String?
    var effort: String?
    var spec: String
    var phase: ChatWorkerPhase

    var modelText: String {
        let model = model.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "chat.orchestration.defaultModel")
        return [model, effort ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var outcome: String {
        guard let job, phase != .running else { return "" }
        return job.summary.isEmpty ? job.outcome ?? "" : job.summary
    }

    var phaseText: String {
        if let job, ChatOrchestrationRuns.failureReason(job) == .limit {
            return String(localized: "chat.orchestration.reason.limit")
        }
        return Self.phaseKeys[phase].map { String(localized: $0) } ?? phase.rawValue
    }
}

struct ChatWorkerPhaseMark: View {
    let phase: ChatWorkerPhase
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        if phase == .running {
            AletheActivitySpinner(.fgMuted)
        } else if phase == .done {
            WebIcon("checkmark").webProfileSized(13).font(metrics.font(size: 10)).foregroundStyle(theme[.statusActive])
        } else {
            Circle().fill(theme[Self.color(phase)]).frame(width: metrics.size(7), height: metrics.size(7))
        }
    }

    static func color(_ phase: ChatWorkerPhase) -> ThemeToken {
        let colors: [ChatWorkerPhase: ThemeToken] = [
            .queued: .statusIdle, .blocked: .statusWaiting, .stopped: .statusDisabled, .failed: .statusStopped,
        ]
        return colors[phase] ?? .statusWorking
    }
}

struct ChatWorkerRow: View {
    private static let specLength = 80
    private static let liveLength = 90

    let worker: ChatWorkerItem
    @Binding var expanded: Bool
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(.xs)) {
            Button { expanded.toggle() } label: { row }
                .buttonStyle(.plain)
                .accessibilityAddTraits(expanded ? .isSelected : [])
            if expanded { detail }
        }
    }

    private var row: some View {
        HStack(spacing: metrics.space(.s)) {
            ChatWorkerPhaseMark(phase: worker.phase).frame(width: metrics.size(14))
            AgentLogo(agent: worker.agent, size: 15)
            Text(verbatim: ChatOrchestration.firstLine(worker.spec, max: Self.specLength))
                .foregroundStyle(theme[.textPrimary])
                .lineLimit(1)
            if !expanded, !worker.outcome.isEmpty {
                Text(verbatim: ChatOrchestration.firstLine(worker.outcome, max: Self.liveLength))
                    .foregroundStyle(theme[.textTertiary])
                    .lineLimit(1)
            }
            Spacer(minLength: metrics.space(.s))
            Text(verbatim: worker.modelText).foregroundStyle(theme[.textTertiary]).lineLimit(1)
            Text(verbatim: worker.phaseText).foregroundStyle(theme[ChatWorkerPhaseMark.color(worker.phase)])
            if let seconds = worker.job?.seconds, seconds > 0 {
                Text(verbatim: "\(Int(seconds.rounded()))s").foregroundStyle(theme[.textTertiary])
            }
            WebIcon(expanded ? "chevron.down" : "chevron.right").webProfileSized(13)
                .font(metrics.font(size: 10))
                .foregroundStyle(theme[.textTertiary])
        }
        .font(metrics.font(.caption))
        .contentShape(Rectangle())
    }

    private var detail: some View {
        VStack(alignment: .leading, spacing: metrics.space(.xs)) {
            HStack(spacing: metrics.space(.s)) {
                Text(verbatim: worker.modelText)
                if let cost = worker.job?.costUSD, cost > 0 { Text(verbatim: String(format: "$%.2f", cost)) }
                if worker.job?.worktree != nil { Text("chat.orchestration.worktree") }
            }
            .font(metrics.font(.caption))
            .foregroundStyle(theme[.textTertiary])
            Text(verbatim: worker.spec)
                .font(metrics.font(.footnote))
                .foregroundStyle(theme[.textSecondary])
                .textSelection(.enabled)
            if worker.phase == .queued {
                Text("chat.orchestration.waitingSlot")
                    .font(metrics.font(.caption))
                    .foregroundStyle(theme[.textTertiary])
            }
            if !worker.outcome.isEmpty {
                ChatWorkerOutcomeView(text: worker.outcome)
                    .padding(metrics.space(.s))
                    .background(theme[worker.phase == .failed ? .statusStoppedSoft : .bgSunken],
                                in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
            }
        }
        .padding(.leading, metrics.space(.xxxl))
    }
}

private struct ChatWorkerOutcomeView: View, Equatable {
    let text: String

    var body: some View {
        MarkdownBlocksView(blocks: MarkdownBlocks.parse(text))
            .textSelection(.enabled)
    }
}
