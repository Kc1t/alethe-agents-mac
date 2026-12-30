import AletheAgents
import AletheModel
import AletheOrchestrator
import Foundation
import Observation

@MainActor
enum OrchestratorWiring {
    static let providerID = "orchestrator"

    static func start(environment: AppEnvironment) {
        let service = environment.orchestrator
        service.workspaceHost = AppWorkspaceControl(environment: environment)
        service.linkedComputers = { [weak environment] in environment?.remoteControl.computers.calls }
        environment.terminals.hooks.serveMcp { [weak service] body, planner in
            await service?.handleMcp(body: body, planner: planner) ?? .unavailable
        }
        environment.terminals.mcp.register(providerID) { [weak environment] context in
            guard let environment else { return [] }
            return servers(for: context, environment: environment)
        }
        followInterface(environment)
        service.workerPanes.start(environment: environment)
    }

    private static func followInterface(_ environment: AppEnvironment) {
        let web = withObservationTracking { environment.interfaceStyle == .web } onChange: { [weak environment] in
            Task { @MainActor in
                guard let environment else { return }
                OrchestratorWiring.followInterface(environment)
            }
        }
        environment.orchestrator.showShells(web)
    }

    private static func servers(for context: McpLaunchContext, environment: AppEnvironment) -> [McpLaunchServer] {
        guard environment.features.isOn(.orchestrator), OrchestratorPlannerLaunch.supports(context.kind),
              let connection = environment.terminals.hooks.connection else { return [] }
        let choice = choice(of: context)
        guard choice != .declined else { return [] }
        let tab = context.project.panes.lazy.flatMap(\.tabs).first { $0.id == context.tab }
        let label = tab.map(environment.terminals.displayName(of:)) ?? chatTitle(of: context, environment: environment)
            ?? AgentLabels.name(for: context.kind.rawValue)
        guard var planner = OrchestratorPlannerLaunch.planner(tab: context.tab.rawValue, label: label,
                                                              kind: context.kind) else { return [] }
        planner.orchestrate = choice == .chosen
        guard OrchestratorPlannerLaunch.usesBridge(context.kind) else {
            environment.orchestrator.registerPlanner(planner.placed(in: context.workingDirectory))
            return [OrchestratorPlannerLaunch.server(endpoint: connection.endpoint, token: connection.token, planner: planner.id)]
        }
        guard let server = bridgeServer(planner: planner.id, endpoint: connection.endpoint, token: connection.token)
        else { return [] }
        environment.orchestrator.registerPlanner(planner.placed(in: context.workingDirectory))
        return [server]
    }

    private static func choice(of context: McpLaunchContext) -> OrchestrationChoice {
        guard let id = ChatPlannerTools.conversation(ofPlanner: context.tab.rawValue) else {
            return context.project.orchestrationChoice(tab: context.tab)
        }
        return context.project.orchestrationChoice(conversation: id)
    }

    private static func chatTitle(of context: McpLaunchContext, environment: AppEnvironment) -> String? {
        guard let id = ChatPlannerTools.conversation(ofPlanner: context.tab.rawValue) else { return nil }
        let title = environment.contentPanes.chats.snapshots[id]?.conversation.title ?? ""
        return title.isEmpty ? nil : title
    }

    private static func bridgeServer(planner: String, endpoint: String, token: String) -> McpLaunchServer? {
        let helper = OrchestratorPlannerLaunch.helper(inApp: Bundle.main.bundleURL)
        guard FileManager.default.isExecutableFile(atPath: helper.path) else { return nil }
        let file = AgentHookHub.folder.appending(path: OrchestratorPlannerLaunch.bridgeFileName(tab: planner))
        guard (try? OrchestratorBridgeFile(endpoint: endpoint, token: token, planner: planner).write(to: file)) != nil
        else { return nil }
        return OrchestratorPlannerLaunch.bridgeServer(helper: helper.path, bridgeFile: file.path)
    }
}
