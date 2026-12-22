import AletheDesign
import AletheModel
import AletheOrchestrator
import SwiftUI

struct SidebarAgents: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        let conversations = environment.agentConversations
        VStack(spacing: 0) {
            header(canClear: conversations.contains { $0.agents.contains(where: \.hasEnded) })
            if conversations.isEmpty {
                empty
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: metrics.size(12)) {
                        ForEach(conversations, content: conversation)
                    }
                    .padding(metrics.size(8))
                }
                .webScrollStyle()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sidebar.agents")
    }

    private func header(canClear: Bool) -> some View {
        HStack(spacing: metrics.size(8)) {
            AletheSectionLabel(Text("agents.title")).lineLimit(1)
            Spacer(minLength: 0)
            if canClear {
                Button { environment.forgetEndedAgents() } label: {
                    Label { Text("agents.clear") } icon: { Image(systemName: "checkmark.circle").webProfileSized(14) }
                }
                .buttonStyle(AletheIconButtonStyle(side: 20))
                .help(Text("agents.clear"))
                .accessibilityIdentifier("sidebar.agents.clear")
            }
        }
        .padding(.horizontal, metrics.size(12))
        .frame(height: metrics.size(34))
        .overlay(alignment: .bottom) { Rectangle().fill(theme[.border]).frame(height: metrics.size(1)) }
    }

    private func conversation(_ conversation: AgentConversation) -> some View {
        VStack(alignment: .leading, spacing: metrics.size(2)) {
            SidebarAgentRow(agent: conversation.planner)
            ForEach(conversation.agents) { agent in
                SidebarAgentRow(agent: agent).padding(.leading, metrics.size(16))
            }
        }
    }

    private var empty: some View {
        VStack(spacing: metrics.size(6)) {
            Text("agents.empty.title")
                .font(metrics.font(size: 13, weight: .semibold))
                .foregroundStyle(theme[.fg])
            Text("agents.empty.detail")
                .font(metrics.font(size: 12))
                .foregroundStyle(theme[.fgMuted])
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, metrics.size(18))
        .padding(.top, metrics.size(28))
        .accessibilityIdentifier("sidebar.agents.empty")
    }
}

private struct SidebarAgentRow: View {
    let agent: ConversingAgent
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var isHovered = false

    private var isFocused: Bool {
        guard let pane = agent.pane, let document = environment.workspace?.document else { return false }
        return document.isShowingAgents && document.workspace.focusedPaneID == pane
    }

    private var detail: String {
        guard agent.link != nil else {
            return agent.tab.map(environment.terminals.displayName(of:)) ?? ""
        }
        let status = String(localized: AgentStatusText.title(agent.outcome))
        let text = agent.text?.split(whereSeparator: \.isNewline).first.map { String($0) }
        return [status, text].compactMap(\.self).joined(separator: " · ")
    }

    var body: some View {
        Button(action: open) {
            HStack(spacing: metrics.size(9)) {
                icon.frame(width: metrics.size(16), height: metrics.size(16))
                VStack(alignment: .leading, spacing: metrics.size(1)) {
                    Text(verbatim: agent.place)
                        .font(metrics.font(size: 12.5, weight: agent.link == nil ? .semibold : .regular))
                        .foregroundStyle(theme[.fg])
                    if !detail.isEmpty {
                        Text(verbatim: detail)
                            .font(metrics.font(size: 11))
                            .foregroundStyle(theme[agent.outcome == .needsPerson ? .statusWaiting : .fgMuted])
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                mark
            }
            .padding(.horizontal, metrics.size(8))
            .frame(minHeight: metrics.size(38))
            .background(theme[.panelHover].opacity(isFocused ? 1 : isHovered ? 0.6 : 0),
                        in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(Text(verbatim: agent.text ?? detail))
        .accessibilityIdentifier("sidebar.agents.row.\(agent.place)")
    }

    @ViewBuilder private var icon: some View {
        if let tab = agent.tab {
            AgentLogo(agent: tab.agent, size: 15)
        } else {
            Image(systemName: "desktopcomputer").webProfileSized(14).foregroundStyle(theme[.fgMuted])
        }
    }

    @ViewBuilder private var mark: some View {
        if agent.isWorking {
            AletheSidebarSizeSpinner()
        } else if [.done, .turnOver].contains(agent.outcome) {
            Text(verbatim: "✓")
                .font(metrics.monoFont(size: 11, weight: .bold))
                .foregroundStyle(theme[.fgMuted])
        } else if let outcome = agent.outcome {
            AletheStatusDot(AgentStatusText.color(outcome), side: 7)
        }
    }

    private func open() {
        environment.showAgents(focusing: agent.pane)
        guard let tab = agent.tab else { return }
        environment.terminals.markRead(tab.id)
        Task { environment.terminals.view(for: tab.id)?.focus() }
    }
}

struct SidebarAgentsBadge: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics

    var body: some View {
        let agents = environment.agentConversations.flatMap(\.agents)
        if agents.contains(where: { $0.outcome == .needsPerson }) {
            AletheStatusDot(.statusWaiting, side: 6).padding(metrics.size(3))
        } else if agents.contains(where: \.isWorking) {
            AletheStatusDot(.statusWorking, side: 6).padding(metrics.size(3))
        }
    }
}

enum AgentStatusText {
    private static let titles: [AgentOutcome: String.LocalizationValue] = [
        .done: "agents.status.done", .question: "agents.status.question", .blocked: "agents.status.blocked",
        .needsPerson: "agents.status.needsPerson", .turnOver: "agents.status.turnOver",
        .unreachable: "agents.status.unreachable",
    ]

    static func title(_ outcome: AgentOutcome?) -> String.LocalizationValue {
        guard let outcome else { return "agents.status.working" }
        return titles[outcome] ?? "agents.status.stopped"
    }

    static func color(_ outcome: AgentOutcome) -> ThemeToken {
        [.needsPerson, .question, .blocked].contains(outcome) ? .statusWaiting : .statusStopped
    }
}
