import Foundation

public enum OrchestratorRetention {
    public static let settledJobLimit = 200
    public static let jobsKeepingDiff = 32
    public static let diffLimitBytes = 512 * 1024
    public static let truncatedNote = "\n[diff truncated]\n"

    public static func capDiff(_ diff: String) -> String {
        guard diff.utf8.count > diffLimitBytes else { return diff }
        let bytes = Array(diff.utf8)
        var end = diffLimitBytes
        while end > 0, bytes[end] & 0xC0 == 0x80 { end -= 1 }
        return (String(bytes: bytes[..<end], encoding: .utf8) ?? "") + truncatedNote
    }
}

extension OrchestratorCore {
    func evictSettledJobs() {
        let settled = order.filter { id in jobs[id].map { isEvictable($0) } ?? false }
        for id in settled.dropLast(OrchestratorRetention.jobsKeepingDiff) { jobs[id]?.diff = nil }
        let evicted = Array(settled.dropLast(OrchestratorRetention.settledJobLimit))
        guard !evicted.isEmpty else { return }
        forgetJobs(evicted)
        notify()
    }

    func forgetJobs(_ ids: [String]) {
        let gone = Set(ids)
        for id in ids {
            teardownWorker(id)
            jobs[id] = nil
        }
        order.removeAll { gone.contains($0) }
        queue.removeAll { gone.contains($0) }
        deliveries.removeAll { gone.contains($0.jobID) }
        activity.forget(ids)
    }

    private func isEvictable(_ job: Job) -> Bool {
        job.settled && workers[job.id] == nil && spawning[job.id] == nil
            && !deliveries.contains { $0.jobID == job.id }
    }
}
