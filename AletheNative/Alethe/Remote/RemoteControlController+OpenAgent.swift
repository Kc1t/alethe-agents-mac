import AletheAgents
import AletheModel
import AletheRemote
import Foundation

extension RemoteControlController {
    func openAgent(_ request: RemoteOpenAgentEvent) {
        guard let environment, let workspace = environment.workspace else { return }
        let kind = AgentKind(rawValue: request.agent)
        let enabled = AgentRegistry.builtin.enabledKinds(environment.preferences?.document.enabledAgents)
        guard kind != .shell, enabled.contains(kind) else { return }
        var opened: TabID?
        workspace.update { opened = $0.openRemoteAgent(request.agent, in: ProjectID(rawValue: request.projectID)) }
        guard let opened else { return }
        let title = String(format: String(localized: "remote.notify.openAgent"), request.deviceName)
        let name = AgentRegistry.builtin.descriptor(for: kind)?.displayName ?? request.agent
        environment.notifier.post(title: title, body: name, agent: request.agent, tab: opened)
    }
}
