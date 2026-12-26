import AletheIntegrations
import Foundation

struct WorkerActivityHub {
    private(set) var jobs: [String: WorkerActivityBuffer] = [:]
    private(set) var retired: [String: UInt64] = [:]
    private(set) var pending: [String] = []
    private var clock: UInt64 = 0
    var observers: [UInt64: AsyncStream<JobActivity>.Continuation] = [:]
    var observerCounter: UInt64 = 0
    var flush: Task<Void, Never>?

    @discardableResult
    mutating func record(_ jobID: String, cwd: String, claude: Bool, message: OrderedJSON, now: UInt64) -> Bool {
        if jobs[jobID] == nil {
            makeRoom()
            jobs[jobID] = WorkerActivityBuffer(nextSeq: retired.removeValue(forKey: jobID) ?? 0)
        }
        clock += 1
        jobs[jobID]?.touched = clock
        let dirty = Self.feed(&jobs[jobID, default: WorkerActivityBuffer()], message: message, cwd: cwd,
                              claude: claude, now: now)
        guard dirty, !pending.contains(jobID) else { return false }
        pending.append(jobID)
        return true
    }

    private static func feed(_ buffer: inout WorkerActivityBuffer, message: OrderedJSON, cwd: String, claude: Bool,
                             now: UInt64) -> Bool {
        if claude {
            ClaudeActivity.record(&buffer, message, cwd: cwd, now: now)
        } else {
            CodexActivity.record(&buffer, message, cwd: cwd, now: now)
        }
        return buffer.dirty
    }

    func snapshot(_ jobID: String) -> JobActivity {
        JobActivity(jobID: jobID, items: jobs[jobID]?.items ?? [])
    }

    mutating func drain() -> [JobActivity] {
        let ids = pending
        pending = []
        return ids.compactMap { id in
            guard let items = jobs[id]?.takeChanged(), !items.isEmpty else { return nil }
            return JobActivity(jobID: id, items: items)
        }
    }

    mutating func forget(_ ids: [String]) {
        for id in ids {
            jobs[id] = nil
            retired[id] = nil
        }
        pending.removeAll { ids.contains($0) }
    }

    private mutating func makeRoom() {
        while jobs.count >= ActivityLimits.maxJobs {
            guard let stale = jobs.min(by: { $0.value.touched < $1.value.touched })?.key else { return }
            retired[stale] = jobs.removeValue(forKey: stale)?.nextSeq
            pending.removeAll { $0 == stale }
        }
    }
}
