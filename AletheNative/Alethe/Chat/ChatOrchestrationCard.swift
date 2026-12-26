import AletheChat
import AletheDesign
import AletheOrchestrator
import SwiftUI

struct ChatOrchestrationRun {
    var jobs: [JobSnapshot] = []
    var attempts: [ChatEarlierAttempt] = []
    var retry: [JobSnapshot] = []

    init(tool: ChatToolBlock, conversation: ChatConversation, snapshot: OrchestratorSnapshot) {
        guard let runID = ChatOrchestration.runID(in: tool.result) else { return }
        let planner = ChatPlannerTools.plannerID(conversation: conversation.id)
        let plannerJobs = ChatOrchestrationRuns.jobs(of: planner, in: snapshot)
        jobs = plannerJobs.filter { $0.runID == runID && $0.supersededBy == nil }
        attempts = ChatOrchestrationRuns.earlierAttempts(plannerJobs, run: runID)
        retry = ChatOrchestrationRuns.retryCandidates(run: jobs, planner: plannerJobs)
    }
}

struct ChatOrchestrationCard: View {
    private static let errorLength = 200

    let tool: ChatToolBlock
    let checks: Int
    let context: ChatOrchestrationContext
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var expanded: Set<String> = []
    @State private var diagram = false

    private var failed: Bool { tool.isError == true }
    private var starting: Bool { tool.endedAt == nil }

    var body: some View {
        let run = ChatOrchestrationRun(tool: tool, conversation: context.conversation,
                                       snapshot: environment.orchestrator.snapshot)
        card(run, workers: workers(run.jobs))
            .padding(metrics.space(.m))
            .background(theme[.panel], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
            .overlay(RoundedRectangle(cornerRadius: metrics.radius(.md)).stroke(theme[.borderSubtle]))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("chat.orchestration")
    }

    private func card(_ run: ChatOrchestrationRun, workers: [ChatWorkerItem]) -> some View {
        VStack(alignment: .leading, spacing: metrics.space(.s)) {
            header(workers, hasJobs: !run.jobs.isEmpty)
            if failed, let result = tool.result {
                Text(verbatim: ChatOrchestration.firstLine(result, max: Self.errorLength))
                    .font(metrics.font(.caption))
                    .foregroundStyle(theme[.statusStopped])
            } else if !failed {
                ChatEarlierAttemptsView(attempts: run.attempts, nextRun: workers.first?.modelText)
                ForEach(workers) { worker in
                    ChatWorkerRow(worker: worker, expanded: binding(worker.id))
                }
                ChatRetryOffer(failed: run.retry, context: context)
                if diagram, !workers.isEmpty {
                    let prompt = ChatOrchestration.prompt(before: tool.id, in: context.conversation)
                    ChatOrchestrationDiagram(prompt: prompt, workers: workers, settled: settled(workers)) {
                        expanded.insert($0)
                    }
                }
            }
        }
    }

    private func header(_ workers: [ChatWorkerItem], hasJobs: Bool) -> some View {
        HStack(spacing: metrics.space(.s)) {
            if busy(workers), !failed {
                ProgressView().controlSize(.mini)
            } else {
                Image(systemName: "point.3.connected.trianglepath.dotted").foregroundStyle(theme[.textSecondary])
            }
            Text("chat.orchestration.title").foregroundStyle(theme[.textPrimary])
            if !failed {
                ForEach(Array(Set(workers.map(\.agent))).sorted(), id: \.self) { AgentLogo(agent: $0, size: 14) }
            }
            if let label = tool.input["label"]?.stringValue, !label.isEmpty {
                Text(verbatim: label).foregroundStyle(theme[.textTertiary]).lineLimit(1)
            }
            Spacer(minLength: metrics.space(.s))
            Text(verbatim: status(workers)).foregroundStyle(theme[.textSecondary])
            if checks > 0 {
                Text(verbatim: String(format: String(localized: "chat.orchestration.checks"), checks))
                    .foregroundStyle(theme[.textTertiary])
            }
            if !workers.isEmpty, !failed {
                Toggle(isOn: $diagram) { Label("chat.orchestration.diagram", systemImage: "flowchart") }
                    .toggleStyle(.button)
                    .controlSize(.small)
            }
            if hasJobs {
                Button(action: context.showBoard) { Image(systemName: "sidebar.right") }
                    .buttonStyle(.borderless)
                    .help(Text("chat.orchestration.open"))
                    .accessibilityLabel(Text("chat.orchestration.open"))
            }
        }
        .font(metrics.font(.caption))
    }

    private func workers(_ jobs: [JobSnapshot]) -> [ChatWorkerItem] {
        let model = tool.input["model"]?.stringValue
        let effort = tool.input["effort"]?.stringValue
        guard jobs.isEmpty else {
            return jobs.map { job in
                ChatWorkerItem(id: job.id, job: job, agent: job.agent, model: job.model ?? model,
                               effort: job.effort ?? effort, spec: job.spec,
                               phase: ChatOrchestrationRuns.phase(of: job))
            }
        }
        let agent = tool.input["agent"]?.stringValue ?? "codex"
        let tasks = tool.input["tasks"]?.arrayValue?.compactMap(\.stringValue) ?? []
        return tasks.enumerated().map { index, spec in
            ChatWorkerItem(id: "task-\(index)", job: nil, agent: agent, model: model, effort: effort, spec: spec,
                           phase: failed ? .failed : .queued)
        }
    }

    private func busy(_ workers: [ChatWorkerItem]) -> Bool {
        starting || workers.contains { $0.phase == .running || $0.phase == .queued }
    }

    private func settled(_ workers: [ChatWorkerItem]) -> Bool {
        !starting && !workers.isEmpty && !busy(workers)
    }

    private func status(_ workers: [ChatWorkerItem]) -> String {
        if failed { return String(localized: "chat.orchestration.failedToStart") }
        if starting { return String(localized: "chat.orchestration.starting") }
        let done = workers.filter { $0.phase == .done }.count
        return String(format: String(localized: "chat.orchestration.progress"), done, workers.count)
    }

    private func binding(_ id: String) -> Binding<Bool> {
        Binding(get: { expanded.contains(id) }, set: { open in
            if open { expanded.insert(id) } else { expanded.remove(id) }
        })
    }
}
