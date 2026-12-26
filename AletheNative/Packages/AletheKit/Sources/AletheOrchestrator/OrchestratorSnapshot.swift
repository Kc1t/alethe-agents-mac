import AletheIntegrations
import Foundation

public struct OrchestratorSnapshot: Hashable, Sendable {
    public var jobs: [JobSnapshot]
    public var planners: [Planner]
    public var shells: [Shell]
    public var running: Int
    public var queued: Int
    public var concurrencyLimit: Int

    public init(
        jobs: [JobSnapshot] = [],
        planners: [Planner] = [],
        shells: [Shell] = [],
        running: Int = 0,
        queued: Int = 0,
        concurrencyLimit: Int = OrchestratorLimits.defaultConcurrency
    ) {
        self.jobs = jobs
        self.planners = planners
        self.shells = shells
        self.running = running
        self.queued = queued
        self.concurrencyLimit = concurrencyLimit
    }

    public var json: OrderedJSON {
        [
            "jobs": .array(jobs.map(\.json)),
            "planners": .array(planners.map(\.json)),
            "shells": .array(shells.map(\.json)),
            "running": .integer(running),
            "queued": .integer(queued),
            "concurrencyLimit": .integer(concurrencyLimit),
        ]
    }
}
