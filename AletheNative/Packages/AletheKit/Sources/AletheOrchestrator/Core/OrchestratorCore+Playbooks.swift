import AletheIntegrations
import AletheModel
import Foundation

extension OrchestratorCore {
    public func setPlaybooks(_ document: OrderedJSON) {
        playbooks = PlaybooksLoaded(document: document, nowMs: Self.nowMs())
    }

    func playbooksTool(_ arguments: OrderedJSONObject) throws(OrchestratorToolError) -> OrderedJSON {
        try PlaybookTool.listing(playbooks, id: PlaybookShape.some(arguments["id"]?.stringValue))
    }

    func delegateTool(
        _ arguments: OrderedJSONObject, planner: String?
    ) async throws(OrchestratorToolError) -> OrderedJSON {
        if PlaybookShape.present(arguments, "playbook") != nil, arguments["queue"]?.boolValue == true {
            throw OrchestratorToolError(
                "queue cannot be combined with playbook: a queued worker would not keep the phase's model, effort, "
                    + "read-only mode or playbook tag; call alethe_delegate without queue")
        }
        let phase = try playbookPhase(arguments, planner: planner)
        let configured = try configuredArguments(phase?.arguments ?? arguments, planner: planner)
        let request = try DelegateRequest(arguments: delegateArguments(configured, planner: planner))
        if arguments["queue"]?.boolValue == true, fitnessReadings[request.agent]?.isStrained == true {
            return try await enqueueDelegate(request, planner: planner)
        }
        let delegated = try await delegate(request, planner: planner)
        guard let phase, case .object(var response) = delegated else { return delegated }
        tagPlaybook(delegated, phase.run.tag)
        response["playbook"] = phase.run.summary
        return .object(response)
    }

    func tagPlaybook(_ delegated: OrderedJSON, _ tag: OrderedJSON) {
        let ids = delegated.objectValue?["jobs"]?.arrayValue?.compactMap { $0.objectValue?["id"]?.stringValue } ?? []
        for id in ids { jobs[id]?.playbook = tag }
        notify()
        persist()
    }

    private func playbookPhase(
        _ arguments: OrderedJSONObject, planner: String?
    ) throws(OrchestratorToolError) -> (arguments: OrderedJSONObject, run: PlaybookPhaseRun)? {
        guard PlaybookShape.present(arguments, "playbook") != nil else { return nil }
        let kind = try Self.delegateChoice(arguments["kind"], "kind", OrchestrationRoutingRule.kinds)
        let effortClass = try Self.delegateChoice(arguments["effortClass"] ?? arguments["effort_class"],
                                                  "effortClass", OrchestrationRoutingRule.efforts)
        let spent = jobs.values.filter { Self.isVisible($0.plannerID, to: planner) }.compactMap(\.costUSD)
            .reduce(0, +)
        let context = PlaybookContext(kind: kind, effortClass: effortClass,
                                      fitness: fitnessReadings.mapValues { PlaybookFitness($0) }, spentUSD: spent)
        var found = try PlaybookTool.delegation(playbooks, arguments: arguments, context: context)
        for key in ["kind", "effortClass", "effort_class"] { found.arguments.removeValue(forKey: key) }
        return found
    }

    static func delegateChoice(
        _ value: OrderedJSON?, _ key: String, _ allowed: [String]
    ) throws(OrchestratorToolError) -> String? {
        guard let value, value != .null else { return nil }
        if let text = value.stringValue, allowed.contains(text) { return text }
        throw OrchestratorToolError(
            "\(key) must be one of \(allowed.joined(separator: ", ")), got \(value.compactRendered())")
    }
}
