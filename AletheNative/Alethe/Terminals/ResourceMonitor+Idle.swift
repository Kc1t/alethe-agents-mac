import AletheAgents
import AletheModel
import Foundation

extension ResourceMonitor {
    func idleCandidates(_ runtimes: [TerminalRuntime], policy: ResourcePolicy, environment: AppEnvironment,
                        now: Date) -> [TabID] {
        let quietEnough = now.timeIntervalSince1970 - TimeInterval(policy.normalized.hiddenAgentIdleMinutes * 60)
        let marked = runtimes.map { runtime in
            guard !runtime.isShell, !runtime.isMounted else { return runtime }
            return withWork(runtime, environment: environment, readsScreen: runtime.lastOutput <= quietEnough)
        }
        return ResourceSupervision.candidates(marked, policy: policy, now: now.timeIntervalSince1970)
    }

    private func withWork(_ runtime: TerminalRuntime, environment: AppEnvironment,
                          readsScreen: Bool) -> TerminalRuntime {
        var result = runtime
        let tab = runtime.tab
        let activity = environment.terminals.activity[tab]
        let saved = environment.workspace?.document.paneHolding(tab)?.pane.tabs.first { $0.id == tab }?.sessionID
        result.isWorking = activity == .working
        result.hasSavedSession = saved?.isEmpty == false
        result.hasBusyWorkers = environment.orchestrator.snapshot.jobs
            .contains { $0.plannerID == tab.rawValue && !$0.status.settled }
        let stillCounts = result.hasSavedSession && !result.isWorking && !result.hasBusyWorkers
            && activity != .needsInput
        let screen = readsScreen && stillCounts ? environment.terminals.view(for: tab)?.viewportText() : nil
        result.waitsForAnswer = activity == .needsInput || screen.map(AgentQuestion.isOpen) == true
        return result
    }
}
