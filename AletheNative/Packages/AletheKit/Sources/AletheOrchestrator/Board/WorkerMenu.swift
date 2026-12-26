import Foundation

public enum WorkerMenuItem: String, CaseIterable, Hashable, Sendable {
    case open
    case stop
    case restart

    private static let active: Set<JobStatus> = [.queued, .running, .blocked]

    public static func items(for job: JobSnapshot) -> [WorkerMenuItem] {
        guard !job.native else { return [.open] }
        return active.contains(job.status) ? [.open, .stop, .restart] : [.open, .restart]
    }
}
