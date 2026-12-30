import AletheIntegrations
import AletheModel
import Foundation

extension OrchestratorCore {
    public func instructions(planner: String?) async -> String? {
        PlannerInstructions.make(
            workers: Array(launchers.launchers.keys), limit: concurrencyLimit, ruleSets: workerRuleSets,
            sideChats: ChatPlannerTools.isChatPlanner(planner), shells: hasShellHost,
            chosen: choseToOrchestrate(planner)
        )
    }

    public func choseToOrchestrate(_ planner: String?) -> Bool {
        planners.first { $0.id == planner }?.orchestrate ?? false
    }

    func guideTool(name: String, arguments: OrderedJSONObject) throws(OrchestratorToolError) -> OrderedJSON {
        if case "alethe_guide" = name { return .string(PlannerInstructions.guide) }
        if case "alethe_playbooks" = name { return try playbooksTool(arguments) }
        guard case "alethe_rules" = name else { throw OrchestratorToolError("unknown tool \(name)") }
        let wanted = arguments["name"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !wanted.isEmpty else { return ["sets": .array(workerRuleSets.map { OrderedJSON.string($0.name) })] }
        let folded = WorkerRuleSet.fold(wanted)
        guard let found = workerRuleSets.first(where: { WorkerRuleSet.fold($0.name) == folded }) else {
            throw OrchestratorToolError(PlannerInstructions.unknownRuleSet(wanted, in: workerRuleSets))
        }
        return .string(found.text)
    }

    static func echoing(_ reply: OrderedJSON, _ decision: String) -> OrderedJSON {
        guard var object = reply.objectValue else { return reply }
        object["decision"] = .string(decision)
        return .object(object)
    }
}
