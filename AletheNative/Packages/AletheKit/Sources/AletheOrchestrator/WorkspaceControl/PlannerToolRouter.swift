import AletheIntegrations

public struct PlannerToolRouter: OrchestratorToolHandler {
    private let core: any OrchestratorToolHandler
    private let workspace: WorkspaceControl?

    public init(core: any OrchestratorToolHandler, workspace: WorkspaceControl?) {
        self.core = core
        self.workspace = workspace
    }

    public var tools: OrderedJSON {
        guard workspace != nil else { return OrchestratorMCP.tools }
        return .array((OrchestratorMCP.tools.arrayValue ?? []) + (WorkspaceControl.tools.arrayValue ?? []))
    }

    public func instructions(planner: String?) async -> String? {
        await core.instructions(planner: planner)
    }

    public func tools(for planner: String?) -> OrderedJSON {
        ChatPlannerTools.tools(tools, for: planner)
    }

    public func callTool(name: String, arguments: OrderedJSONObject, planner: String?) async throws -> OrderedJSON {
        if name == ChatPlannerTools.offerChat { return try ChatPlannerTools.offer(arguments, planner: planner) }
        guard let workspace, await workspace.handles(name) else {
            return try await core.callTool(name: name, arguments: arguments, planner: planner)
        }
        return try await workspace.callTool(name: name, arguments: arguments, planner: planner)
    }
}
