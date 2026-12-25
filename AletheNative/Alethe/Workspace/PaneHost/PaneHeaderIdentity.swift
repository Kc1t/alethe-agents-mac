import AletheDesign
import AletheModel
import SwiftUI

struct PaneHeaderIdentity: View {
    let tab: PaneTab
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    private var project: String? {
        guard let document = environment.workspace?.document, document.isShowingAgents else { return nil }
        return document.paneHolding(tab.id)?.project.name
    }

    var body: some View {
        AgentLogo(agent: tab.agent, size: 16, templateColor: theme[AgentTokens.accent(for: tab.agent)])
            .frame(width: metrics.size(18), height: metrics.size(18))
        if let project {
            Text(verbatim: project)
                .font(metrics.font(size: 12, weight: .semibold))
                .foregroundStyle(theme[.fgMuted])
                .lineLimit(1)
                .layoutPriority(1)
        }
    }
}
