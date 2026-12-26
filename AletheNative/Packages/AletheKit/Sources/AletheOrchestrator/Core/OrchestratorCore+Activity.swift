import AletheIntegrations
import Foundation

extension OrchestratorCore {
    public func jobActivity(_ jobID: String) -> JobActivity {
        activity.snapshot(jobID)
    }

    public func activityUpdates(
        bufferingPolicy: AsyncStream<JobActivity>.Continuation.BufferingPolicy = .bufferingNewest(256)
    ) -> AsyncStream<JobActivity> {
        let (stream, continuation) = AsyncStream.makeStream(of: JobActivity.self, bufferingPolicy: bufferingPolicy)
        activity.observerCounter += 1
        let id = activity.observerCounter
        activity.observers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeActivityObserver(id) }
        }
        scheduleActivityFlush()
        return stream
    }

    func recordActivity(_ message: OrderedJSON, jobID: String) {
        guard let job = jobs[jobID] else { return }
        let woke = activity.record(jobID, cwd: job.cwd, claude: job.agent == WorkerAgent.claude, message: message,
                                   now: Self.nowMs())
        if woke { scheduleActivityFlush() }
    }

    private func removeActivityObserver(_ id: UInt64) {
        activity.observers[id] = nil
    }

    private func scheduleActivityFlush() {
        guard activity.flush == nil, !activity.observers.isEmpty, !activity.pending.isEmpty else { return }
        activity.flush = Task { [weak self] in
            try? await Task.sleep(for: ActivityLimits.flushEvery)
            await self?.flushActivity()
        }
    }

    private func flushActivity() {
        activity.flush = nil
        let updates = activity.drain()
        for update in updates {
            for continuation in activity.observers.values { continuation.yield(update) }
        }
        scheduleActivityFlush()
    }
}
