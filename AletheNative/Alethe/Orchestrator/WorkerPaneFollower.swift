import AletheModel
import AletheOrchestrator
import Foundation
import Observation

@MainActor
final class WorkerPaneFollower {
    private struct Seen {
        let jobs: [JobSnapshot]
        let ready: Bool
        let enabled: Bool
    }

    private weak var environment: AppEnvironment?
    private var plan = WorkersOnScreen()
    private var enabled = false
    private var closing: [String: Task<Void, Never>] = [:]

    func start(environment: AppEnvironment) {
        guard self.environment == nil else { return }
        self.environment = environment
        follow()
    }

    static func isEnabled(_ environment: AppEnvironment) -> Bool {
        environment.interfaceStyle == .web && environment.features.isOn(.orchestrator)
            && environment.preferences?.document.workersOnScreen == true
    }

    private func follow() {
        guard let environment else { return }
        let seen = withObservationTracking {
            Seen(jobs: environment.orchestrator.snapshot.jobs, ready: environment.orchestrator.hasSnapshot,
                 enabled: Self.isEnabled(environment))
        } onChange: { [weak self] in
            Task { @MainActor in self?.follow() }
        }
        apply(seen)
    }

    private func apply(_ seen: Seen) {
        if seen.enabled != enabled {
            enabled = seen.enabled
            plan.enable(enabled, current: seen.ready ? seen.jobs : nil)
        }
        guard seen.ready else { return }
        let step = plan.step(seen.jobs, enabled: enabled)
        let document = environment?.workspace?.document
        for job in step.released where closing[job] == nil && document?.workerPane(for: job) != nil {
            scheduleClose(job)
        }
        for job in step.open { open(job) }
    }

    private func open(_ job: JobSnapshot) {
        guard let environment, let workspace = environment.workspace else { return }
        let places = workspace.document.workspace
        let fallback = places.selectedProjectID ?? places.openProjectIDs.first
        let planner = job.plannerID.map { TabID(rawValue: $0) }
        var opened: PaneID?
        workspace.update { opened = $0.openWorkerPane(jobId: job.id, plannerTab: planner, fallback: fallback) }
        if opened != nil, environment.showingHome { environment.showingHome = false }
    }

    private func scheduleClose(_ jobID: String) {
        closing[jobID] = Task { @MainActor [weak self] in
            try? await Task.sleep(for: WorkerPanes.closeDelay)
            self?.close(jobID)
        }
    }

    private func close(_ jobID: String) {
        closing[jobID] = nil
        environment?.workspace?.update { $0.closeWorkerPanes(for: [jobID]) }
    }
}
