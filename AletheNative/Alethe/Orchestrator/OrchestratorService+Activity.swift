import AletheOrchestrator
import Foundation

extension OrchestratorService {
    func activity(job: String) async -> JobActivity? {
        await prepared()?.jobActivity(job)
    }

    func activityUpdates() async -> AsyncStream<JobActivity>? {
        await prepared()?.activityUpdates()
    }
}
