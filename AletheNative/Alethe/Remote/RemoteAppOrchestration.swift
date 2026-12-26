import AletheIntegrations
import AletheModel
import AletheOrchestrator
import AletheRemote
import Foundation

@MainActor
final class RemoteAppOrchestration: RemoteOrchestrationSource {
    private weak var environment: AppEnvironment?

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    func boardJobs() async -> [RemoteBoardJob] {
        environment?.orchestrator.snapshot.jobs.map(Self.job) ?? []
    }

    func sharedProjectFolders() async -> [String] {
        environment?.workspace?.document.remoteSharedProjectFolders ?? []
    }

    nonisolated static func job(_ job: JobSnapshot) -> RemoteBoardJob {
        RemoteBoardJob(id: job.id, agent: job.agent, status: job.status.rawValue, cwd: job.cwd, spec: job.spec,
                       summary: job.summary, outcome: job.outcome, seconds: job.seconds, costUSD: job.costUSD,
                       needsApproval: job.pendingApproval.map { $0 != .null } ?? false,
                       isSuperseded: job.supersededBy != nil)
    }
}
