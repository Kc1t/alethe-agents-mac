import AletheIntegrations
import Foundation

public enum ChatWorkerPhase: String, Hashable, Sendable {
    case queued, running, blocked, done, stopped, failed
}

public enum ChatFailureReason: String, Hashable, Sendable {
    case limit, error, stopped
}

public struct ChatEarlierAttempt: Hashable, Sendable {
    public var job: JobSnapshot
    public var reason: ChatFailureReason
    public var takenBy: JobSnapshot?
}

public enum ChatOrchestrationRuns {
    static let limitPattern = #"usage limit|rate.?limit|limit (?:reached|exceeded)|hit your .*limit|quota|"#
        + #"out of (?:credits|tokens)|\b429\b"#
    static let failed: Set<JobStatus> = [.failed, .cancelled, .interrupted]
    static let active: Set<JobStatus> = [.queued, .running, .blocked]
    static let phases: [JobStatus: ChatWorkerPhase] = [
        .queued: .queued, .running: .running, .blocked: .blocked, .done: .done, .released: .done,
        .cancelled: .stopped, .interrupted: .stopped,
    ]

    public static func jobs(of planner: String, in snapshot: OrchestratorSnapshot) -> [JobSnapshot] {
        snapshot.jobs.filter { $0.plannerID == planner }
    }

    public static func activity(of planner: String, in snapshot: OrchestratorSnapshot) -> ChatPlannerActivity {
        jobs(of: planner, in: snapshot).filter { $0.supersededBy == nil && $0.status != .released }
            .reduce(into: ChatPlannerActivity()) { activity, job in
                activity.total += 1
                if job.status == .running || job.status == .queued { activity.running += 1 }
                if job.status == .done { activity.settled += 1 }
                if job.status == .blocked || job.pendingApproval != nil { activity.blocked += 1 }
            }
    }

    public static func runNumber(_ runID: String) -> Int {
        let number = runID.hasPrefix("run-") ? runID.dropFirst(4) : Substring(runID)
        let digits = number.prefix { $0.isASCII && $0.isNumber }
        return Int(digits) ?? 0
    }

    public static func phase(of job: JobSnapshot) -> ChatWorkerPhase {
        if job.pendingApproval != nil { return .blocked }
        return phases[job.status] ?? .failed
    }

    public static func failureReason(_ job: JobSnapshot) -> ChatFailureReason? {
        guard failed.contains(job.status) else { return nil }
        if job.quota?.objectValue?["status"]?.stringValue == "rejected" { return .limit }
        let text = (job.outcome ?? "") + "\n" + job.summary
        if text.range(of: limitPattern, options: [.regularExpression, .caseInsensitive]) != nil { return .limit }
        return job.status == .failed ? .error : .stopped
    }

    public static func takeover(of job: JobSnapshot, in jobs: [JobSnapshot]) -> JobSnapshot? {
        guard let replacement = job.supersededBy else { return nil }
        return jobs.first { $0.id == replacement }
    }

    public static func earlierAttempts(_ jobs: [JobSnapshot], run runID: String) -> [ChatEarlierAttempt] {
        let current = runNumber(runID)
        return jobs.compactMap { job in
            let run = runNumber(job.runID)
            guard run < current || (run == current && job.supersededBy != nil),
                  let reason = failureReason(job), reason != .stopped else { return nil }
            return ChatEarlierAttempt(job: job, reason: reason, takenBy: takeover(of: job, in: jobs))
        }
    }

    public static func retryCandidates(
        run runJobs: [JobSnapshot], planner plannerJobs: [JobSnapshot]
    ) -> [JobSnapshot] {
        guard let first = runJobs.first, !runJobs.contains(where: { active.contains($0.status) }) else { return [] }
        let current = runNumber(first.runID)
        guard !plannerJobs.contains(where: { runNumber($0.runID) > current }) else { return [] }
        return runJobs.filter { job in
            let reason = failureReason(job)
            return (reason == .limit || reason == .error) && job.supersededBy == nil
        }
    }

    public static func retryPrompt(_ failed: [JobSnapshot], agent: String) -> String {
        let tasks = failed.enumerated()
            .map { "\($0.offset + 1). \($0.element.spec.trimmingCharacters(in: .whitespacesAndNewlines))" }
            .joined(separator: "\n\n")
        return "These \(failed.count) delegated tasks did not finish. Delegate them again to \(agent) workers, "
            + "with the same briefs:\n\n\(tasks)"
    }
}

public struct ChatPlannerActivity: Hashable, Sendable {
    public var total = 0
    public var running = 0
    public var settled = 0
    public var blocked = 0

    public init() {}
}
