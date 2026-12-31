import AletheDesign
import SwiftUI

struct HomeLessonDrawing: View {
    let page: Int
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    private let agents = ["claude", "codex", "opencode"]

    var body: some View {
        Group {
            if page == 0 {
                VStack(alignment: .leading, spacing: metrics.size(18)) {
                    Text("home.learn.ask.example")
                    HStack {
                        AgentLogo(agent: "claude", size: 16)
                        Text(verbatim: "Claude Code")
                        Spacer()
                        Image(systemName: "arrow.up")
                    }
                }.padding(metrics.size(18)).aletheCard().padding(metrics.size(28))
            } else if page == 1 {
                VStack(alignment: .leading, spacing: metrics.size(10)) {
                    HStack { AletheMatrixMark(.waiting); Text("home.learn.waiting") }
                    HStack { AletheSidebarSizeSpinner(); Text("agents.status.working") }
                    HStack { AletheMatrixMark(.finished); Text("agents.status.done") }
                    HStack { AletheMatrixMark(.idle); Text("home.learn.idle") }
                }.frame(maxWidth: .infinity)
            } else if page == 2 {
                VStack(alignment: .leading, spacing: metrics.size(9)) {
                    ForEach(agents, id: \.self) { agent in
                        HStack(spacing: metrics.size(12)) {
                            AgentLogo(agent: agent, size: 20)
                                .frame(width: metrics.size(36), height: metrics.size(36))
                                .background(theme[.bgElevated], in: RoundedRectangle(cornerRadius: metrics.size(11)))
                            RoundedRectangle(cornerRadius: metrics.size(2)).fill(theme[.border])
                                .frame(width: metrics.size(130), height: metrics.size(5))
                        }
                    }
                }
            } else {
                HStack(spacing: metrics.size(8)) {
                    ForEach(agents, id: \.self) { agent in
                        VStack(alignment: .leading, spacing: metrics.size(12)) {
                            AgentLogo(agent: agent, size: 20)
                            RoundedRectangle(cornerRadius: metrics.size(2)).fill(theme[.border])
                                .frame(height: metrics.size(4))
                            RoundedRectangle(cornerRadius: metrics.size(2)).fill(theme[.border])
                                .frame(height: metrics.size(4)).padding(.trailing, metrics.size(18))
                        }.padding(metrics.size(12)).aletheCard()
                    }
                }.padding(metrics.size(28))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme[.bg], in: RoundedRectangle(cornerRadius: metrics.size(10)))
        .overlay(RoundedRectangle(cornerRadius: metrics.size(10)).strokeBorder(theme[.border]))
        .accessibilityHidden(true)
    }
}
