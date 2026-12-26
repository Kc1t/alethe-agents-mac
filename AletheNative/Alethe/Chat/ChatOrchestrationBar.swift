import AletheChat
import AletheDesign
import AletheOrchestrator
import SwiftUI

struct ChatOrchestrationBar: View {
    let context: ChatOrchestrationContext
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var open = false

    var body: some View {
        let planner = ChatPlannerTools.plannerID(conversation: context.conversation.id)
        let jobs = ChatOrchestrationRuns.jobs(of: planner, in: environment.orchestrator.snapshot)
        if !jobs.isEmpty {
            VStack(alignment: .leading, spacing: metrics.space(.s)) {
                if open, let latest = ChatOrchestration.latestDelegate(in: context.conversation) {
                    ScrollView {
                        ChatOrchestrationCard(tool: latest.tool, checks: latest.checks, context: context)
                    }
                    .frame(maxHeight: metrics.size(320))
                }
                bar(jobs)
            }
            .padding(.horizontal, metrics.space(.m))
            .padding(.vertical, metrics.space(.xs))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("chat.orchestration.pinned")
        }
    }

    private func bar(_ jobs: [JobSnapshot]) -> some View {
        let phases = jobs.map(ChatOrchestrationRuns.phase(of:))
        let blocked = phases.filter { $0 == .blocked }.count
        let running = phases.filter { $0 == .running }.count
        let latest = ChatOrchestration.latestDelegate(in: context.conversation)
        return HStack(spacing: metrics.space(.s)) {
            Button { open.toggle() } label: {
                HStack(spacing: metrics.space(.s)) {
                    if running > 0 { ProgressView().controlSize(.mini) }
                    Text("chat.orchestration.title").foregroundStyle(theme[.textPrimary])
                    Text(verbatim: "·").foregroundStyle(theme[.textQuaternary])
                    Text(verbatim: String(format: String(localized: "chat.orchestration.workers"), jobs.count))
                    Text(verbatim: "·").foregroundStyle(theme[.textQuaternary])
                    Text(verbatim: status(blocked: blocked, running: running))
                        .foregroundStyle(theme[blocked > 0 ? .statusWaiting : .textSecondary])
                    if latest != nil { Image(systemName: open ? "chevron.down" : "chevron.up") }
                }
            }
            .buttonStyle(.plain)
            .disabled(latest == nil)
            .help(Text(open ? Self.hide : Self.show))
            Spacer(minLength: metrics.space(.s))
            Button(action: context.showBoard) { Image(systemName: "sidebar.right") }
                .buttonStyle(.borderless)
                .help(Text("chat.orchestration.open"))
                .accessibilityLabel(Text("chat.orchestration.open"))
        }
        .font(metrics.font(.caption))
        .foregroundStyle(theme[.textSecondary])
        .padding(.horizontal, metrics.space(.m))
        .padding(.vertical, metrics.space(.s))
        .background(theme[blocked > 0 ? .statusWaitingSoft : .panel],
                    in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
    }

    private static var show: LocalizedStringKey { "chat.orchestration.pinned.show" }
    private static var hide: LocalizedStringKey { "chat.orchestration.pinned.hide" }

    private func status(blocked: Int, running: Int) -> String {
        if blocked > 0 { return String(format: String(localized: "chat.orchestration.waiting"), blocked) }
        if running > 0 { return String(format: String(localized: "chat.orchestration.running"), running) }
        return String(localized: "chat.orchestration.settled")
    }
}
