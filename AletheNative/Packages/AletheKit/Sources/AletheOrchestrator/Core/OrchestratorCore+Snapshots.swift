import Foundation

struct SnapshotPump: Sendable {
    static let every: Duration = .milliseconds(200)

    var lastSent: ContinuousClock.Instant?
    var flush: Task<Void, Never>?
}

extension OrchestratorCore {
    func markSnapshotChanged() {
        guard snapshotPump.flush == nil else { return }
        let now = ContinuousClock.now
        guard let lastSent = snapshotPump.lastSent, now < lastSent.advanced(by: SnapshotPump.every) else {
            sendSnapshot(at: now)
            return
        }
        let due = lastSent.advanced(by: SnapshotPump.every)
        snapshotPump.flush = Task { [weak self] in
            try? await Task.sleep(until: due, clock: .continuous)
            await self?.flushSnapshot()
        }
    }

    private func flushSnapshot() {
        snapshotPump.flush = nil
        sendSnapshot(at: ContinuousClock.now)
    }

    private func sendSnapshot(at instant: ContinuousClock.Instant) {
        snapshotPump.lastSent = instant
        publishSnapshot()
    }
}
