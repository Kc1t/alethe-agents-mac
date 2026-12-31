import AletheAgents

@MainActor
enum HomeAgentAvailability {
    static func installed(_ environment: AppEnvironment) -> [AgentKind] {
        AgentRegistry.builtin.descriptors.compactMap { agent in
            guard !agent.isShell, let command = agent.cliCommand,
                  environment.launchers.resolve(command,
                    override: environment.preferences?.document.cliPaths?[agent.kind.rawValue]) != nil else {
                return nil
            }
            return agent.kind
        }
    }
}
