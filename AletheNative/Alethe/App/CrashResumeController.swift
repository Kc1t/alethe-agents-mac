import AletheAgents
import AletheModel
import AletheTerminal
import Foundation
import Observation

@Observable
@MainActor
final class CrashResumeController {
    struct Row: Identifiable, Equatable {
        let ref: WorkingAgentRef
        let agent: String
        let name: String
        let projectName: String
        let cwd: String
        var status: ResumeStatus
        var id: String { ref.tabId }
    }

    enum Phase: Equatable {
        case review
        case running
        case done
    }

    static let recordInterval: Duration = .seconds(2)

    private(set) var rows: [Row] = []
    private(set) var phase = Phase.review
    private(set) var sent = 0

    @ObservationIgnored private weak var environment: AppEnvironment?
    @ObservationIgnored private var file: WorkingAgentsFile?
    @ObservationIgnored private var loop: Task<Void, Never>?

    func start(environment: AppEnvironment, folder: URL) -> [WorkingAgentRef] {
        guard self.file == nil else { return [] }
        self.environment = environment
        var record = WorkingAgentsFile(folder: folder)
        let interrupted = record.take()
        self.file = record
        loop = Task { [weak self] in
            while !Task.isCancelled {
                self?.record()
                try? await Task.sleep(for: Self.recordInterval)
            }
        }
        return interrupted
    }

    func offer(_ refs: [WorkingAgentRef]) {
        guard let document = environment?.workspace?.document, let terminals = environment?.terminals else { return }
        rows = CrashResume.offerable(refs, in: document).compactMap { ref in
            guard let holder = document.paneHolding(ref.tab),
                  let tab = holder.pane.tabs.first(where: { $0.id == ref.tab }) else { return nil }
            return Row(ref: ref, agent: tab.agent, name: terminals.displayName(of: tab),
                       projectName: holder.project.name, cwd: tab.workingDirectory ?? holder.project.folder,
                       status: .queued)
        }
        phase = .review
        sent = 0
    }

    func resumeAll() async {
        guard phase == .review, !rows.isEmpty else { return }
        phase = .running
        let message = String(localized: "crash.resumeAgentsMessage")
        sent = await ResumeRun.run(rows.map(\.ref), message: message, io: io()) { [weak self] ref, status in
            self?.set(status, for: ref)
        }
        for row in rows where row.status != .sent { set(.failed, for: row.ref) }
        phase = .done
    }

    private func set(_ status: ResumeStatus, for ref: WorkingAgentRef) {
        guard let index = rows.firstIndex(where: { $0.ref == ref }) else { return }
        rows[index].status = status
    }

    private func record() {
        guard let environment, let document = environment.workspace?.document else { return }
        let working = Set(environment.terminals.activity.filter { $0.value == .working }.keys)
        file?.record(CrashResume.workingAgents(in: document, working: working))
    }

    private func io() -> ResumeIO {
        let clock = ContinuousClock()
        let started = clock.now
        return ResumeIO(
            exists: { [weak self] ref in self?.environment?.workspace?.document.paneHolding(ref.tab) != nil },
            focus: { [weak self] ref in self?.focus(ref) },
            isReady: { [weak self] ref in self?.isReady(ref) ?? .failed },
            quietFor: { [weak self] ref in self?.environment?.terminals.view(for: ref.tab)?.quietFor ?? .zero },
            submit: { [weak self] ref, message in await self?.submit(message, to: ref) == true },
            elapsed: { clock.now - started },
            sleep: { try? await Task.sleep(for: $0) })
    }

    private func focus(_ ref: WorkingAgentRef) {
        guard let environment, let workspace = environment.workspace,
              let holder = workspace.document.paneHolding(ref.tab),
              let tab = holder.pane.tabs.first(where: { $0.id == ref.tab }) else { return }
        let web = environment.interfaceStyle == .web
        workspace.update { document in
            if web {
                document.updatePane(holder.pane.id) { $0.activeTabID = ref.tab }
                document.focusWebPane(holder.pane.id)
            } else {
                if document.activeWorkspaceTab?.shownIDs?.contains(holder.pane.id) != true {
                    document.openInTab(holder.project.id)
                }
                document.activateTab(ref.tab)
            }
        }
        environment.showingHome = false
        environment.terminals.ensureStarted(tab, in: holder.project, environment: environment)
    }

    private func isReady(_ ref: WorkingAgentRef) -> ResumeReadiness {
        guard let terminals = environment?.terminals, let state = terminals.states[ref.tab] else { return .waiting }
        guard state == .running, terminals.launches[ref.tab]?.resumed == true,
              !terminals.retriedFresh.contains(ref.tab) else { return .failed }
        return terminals.view(for: ref.tab) == nil ? .waiting : .ready
    }

    private func submit(_ message: String, to ref: WorkingAgentRef) async -> Bool {
        guard let environment, isReady(ref) == .ready, let view = environment.terminals.view(for: ref.tab),
              let pane = environment.workspace?.document.paneHolding(ref.tab)?.pane,
              let tab = pane.tabs.first(where: { $0.id == ref.tab }) else { return false }
        let style: PromptDelivery.Style = tab.agent == AgentKind.opencode.rawValue ? .typeAndConfirm : .paste
        return await view.deliverPrompt(message, style: style, gate: nil)
    }
}
