import AletheAgents
import AletheChat
import AletheModel
import AletheOrchestrator
import Foundation

@MainActor
enum ChatOrchestrationLaunch {
    static func tools(_ environment: AppEnvironment) -> @Sendable (ChatConversation) async -> ChatToolLaunch {
        { [weak environment] conversation in
            await MainActor.run { launch(conversation, environment: environment) }
        }
    }

    static func launch(_ conversation: ChatConversation, environment: AppEnvironment?) -> ChatToolLaunch {
        guard let environment, ChatFiles.isFileSafe(conversation.id),
              let project = project(of: conversation, in: environment) else { return ChatToolLaunch() }
        let kind = AgentKind(rawValue: conversation.agent.rawValue)
        let planner = TabID(rawValue: ChatPlannerTools.plannerID(conversation: conversation.id))
        let context = McpLaunchContext(tab: planner, kind: kind, project: project, workingDirectory: conversation.cwd)
        let launched = environment.terminals.mcp.launch(for: context)
        guard kind == .codex else { return ChatToolLaunch(mcpConfigs: launched.configPath.map { [$0] } ?? []) }
        return ChatToolLaunch(codexConfig: McpLaunchConfig.codexArguments(launched.servers))
    }

    private static func project(of conversation: ChatConversation, in environment: AppEnvironment) -> Project? {
        guard let projects = environment.workspace?.document.projects else { return nil }
        if let id = conversation.projectId, let found = projects.first(where: { $0.id.rawValue == id }) { return found }
        let pane = PaneContent.chat(conversationId: conversation.id)
        return projects.first { project in project.panes.contains { $0.content == pane } }
    }
}
