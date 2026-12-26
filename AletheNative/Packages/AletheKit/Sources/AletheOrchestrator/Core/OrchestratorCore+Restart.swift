import AletheIntegrations
import Foundation

extension OrchestratorCore {
    static let replaceableStatuses: Set<JobStatus> = [.interrupted, .cancelled, .failed]
    static let activeStatuses: Set<JobStatus> = [.queued, .running, .blocked]

    func supersedeEarlier(_ spec: String, planner: String?, by id: String) {
        for (key, earlier) in jobs where earlier.supersededBy == nil && earlier.plannerID == planner
            && earlier.spec == spec && Self.replaceableStatuses.contains(earlier.status) {
            jobs[key]?.supersededBy = id
        }
    }

    public func restart(_ jobID: String) async throws -> OrderedJSON {
        guard let job = jobs[jobID] else { throw OrchestratorToolError("unknown job \(jobID)") }
        if Self.activeStatuses.contains(job.status) { cancel([jobID]) }
        let arguments = Self.restartArguments(job)
        let restarted = try await callTool(name: "alethe_delegate", arguments: arguments, planner: job.plannerID)
        if let tag = job.playbook { tagPlaybook(restarted, tag) }
        return restarted
    }

    static func restartArguments(_ job: Job) -> OrderedJSONObject {
        let repository = job.worktree.map { path in
            URL(filePath: path).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().path
        }
        var arguments: OrderedJSONObject = [
            "tasks": .array([.string(job.spec)]),
            "cwd": .string(repository ?? job.cwd),
            "isolate": .bool(job.worktree != nil),
            "askForApproval": .bool(job.approvalPolicy.contains("granular")),
            "webSearch": .bool(job.webSearch),
            "agent": .string(job.agent),
            "readOnly": .bool(job.sandbox == "read-only"),
            "timeoutSeconds": .unsigned((job.timeoutMs ?? 0) / 1000),
        ]
        if let label = job.runLabel { arguments["label"] = .string(label) }
        if let rules = job.rulesName { arguments["rules"] = .string(rules) }
        if let model = job.model { arguments["model"] = .string(model) }
        if let effort = job.effort { arguments["effort"] = .string(effort) }
        return arguments
    }
}
