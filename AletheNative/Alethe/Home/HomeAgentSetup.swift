import AletheAgents
import AletheDesign
import SwiftUI

struct HomeAgentSetup: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.openSettings) private var openSettings
    @Environment(\.metrics) private var metrics
    @State private var selected: AgentDescriptor?
    let rescan: () -> Void
    private let kinds: [AgentKind] = [.claude, .codex, .opencode, .cursor]

    var body: some View {
        VStack(spacing: metrics.size(14)) {
            Text("home.agents.choose").font(metrics.font(size: 16, weight: .semibold))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: metrics.size(115)))], spacing: metrics.size(10)) {
                ForEach(kinds, id: \.self) { kind in
                    if let descriptor = AgentRegistry.builtin.descriptor(for: kind) {
                        Button { selected = descriptor } label: {
                            VStack(spacing: metrics.size(8)) {
                                AgentLogo(agent: kind.rawValue, size: 28)
                                Text(verbatim: descriptor.displayName)
                                Text("agentInstall.install")
                            }.frame(maxWidth: .infinity).padding(metrics.size(16))
                        }.buttonStyle(.plain).aletheCard()
                    }
                }
            }
            Button("home.recent.viewAll") {
                environment.settingsTab = .agents
                openSettings()
            }.buttonStyle(.plain)
            Button("onboarding.web.agentsRescan") { rescan() }.buttonStyle(.plain)
        }
        .sheet(item: $selected, onDismiss: rescan) { AgentInstallSheet(agent: $0, mode: .install) }
    }
}
