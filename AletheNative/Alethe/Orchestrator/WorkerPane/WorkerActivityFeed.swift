import AletheOrchestrator
import Foundation
import Observation

@Observable
@MainActor
final class WorkerActivityFeed {
    static let shownLimit = 400

    let jobID: String
    private(set) var items: [WorkerActivityItem] = []
    private(set) var available: Bool?
    @ObservationIgnored private var byID: [String: WorkerActivityItem] = [:]

    init(jobID: String) {
        self.jobID = jobID
    }

    var hiddenCount: Int { max(0, items.count - Self.shownLimit) }

    var shown: ArraySlice<WorkerActivityItem> { items.suffix(Self.shownLimit) }

    func follow(_ service: OrchestratorService) async {
        guard let updates = await service.activityUpdates() else {
            available = false
            return
        }
        let buffer = await service.activity(job: jobID)
        merge(buffer?.items ?? [])
        available = buffer != nil
        for await update in updates where update.jobID == jobID {
            merge(update.items)
        }
    }

    private func merge(_ batch: [WorkerActivityItem]) {
        guard !batch.isEmpty else { return }
        for item in batch { byID[item.id] = item }
        items = byID.values.sorted { ($0.seq, $0.at) < ($1.seq, $1.at) }
    }
}
