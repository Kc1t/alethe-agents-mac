import AletheDesign
import SwiftUI

struct HomeEmptyProjects: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    private let agents = ["claude", "codex", "opencode"]
    private let widths: [CGFloat] = [240, 175, 270]

    var body: some View {
        VStack(spacing: metrics.size(14)) {
            VStack(spacing: metrics.size(20)) {
                ForEach(Array(agents.enumerated()), id: \.offset) { index, agent in
                    HStack(spacing: metrics.size(13)) {
                        AgentLogo(agent: agent, size: 20).saturation(0)
                            .frame(width: metrics.size(38), height: metrics.size(38))
                            .background(theme[.bgElevated], in: RoundedRectangle(cornerRadius: metrics.size(11)))
                        VStack(alignment: .leading, spacing: metrics.size(8)) {
                            RoundedRectangle(cornerRadius: metrics.size(3)).fill(theme[.border])
                                .frame(maxWidth: metrics.size(widths[index])).frame(height: metrics.size(7))
                            RoundedRectangle(cornerRadius: metrics.size(3)).fill(theme[.border])
                                .frame(maxWidth: metrics.size(widths[index] * 0.6)).frame(height: metrics.size(7))
                        }
                        Spacer(minLength: 0)
                    }.opacity(0.5 / Double(index + 1))
                }
            }.accessibilityHidden(true)
            Text("home.continue.empty").font(metrics.font(size: 16, weight: .semibold))
            Button("workspace.webEmpty.newProject") { environment.editorRequest = .newProject(.ungrouped) }
                .buttonStyle(AletheButtonStyle(.primary))
        }.padding(.vertical, metrics.size(18))
    }
}
