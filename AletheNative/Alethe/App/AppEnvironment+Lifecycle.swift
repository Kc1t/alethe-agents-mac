import AletheModel
import Foundation

extension AppEnvironment {
    var runningTerminals: (agents: Int, shells: Int) {
        guard let document = workspace?.document else { return (0, 0) }
        var agents = 0, shells = 0
        for (tab, _) in terminals.running {
            if document.paneHolding(tab)?.pane.tabs.first(where: { $0.id == tab })?.agent == "shell" {
                shells += 1
            } else {
                agents += 1
            }
        }
        return (agents, shells)
    }

    func flush() async {
        await activity.finish()
        await remoteControl.stop()
        await router9.stop()
        await discordPresence.stop()
        await plugins?.shutdown()
        await extensions?.shutdown()
        await terminals.endAllForQuit()
        await orchestrator.shutdown()
        terminals.hooks.stop()
        await playwright.stop()
        await multiagent.stop()
        await workspace?.flush()
        await preferences?.flush()
        await promptHistory?.flush()
        await pullRequestReviews?.flush()
        await profiles?.flush()
    }
}
