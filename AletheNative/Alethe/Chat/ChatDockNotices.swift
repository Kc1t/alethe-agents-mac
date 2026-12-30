import AletheAgents
import AletheChat
import AletheDesign
import SwiftUI

struct ChatDockNotices: View {
    private static let usageWindow = "5h"

    let snapshot: ChatSessionSnapshot
    let actions: ChatPaneActions
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    private var conversation: ChatConversation { snapshot.conversation }

    private var used: Double? {
        let windows = environment.usage.usage[AgentKind(rawValue: conversation.agent.rawValue)]?.windows ?? []
        let short = windows.first { $0.label == Self.usageWindow }
        let window = conversation.agent == .codex ? short ?? windows.first : short
        return window?.usedPercent.rounded()
    }

    var body: some View {
        if conversation.openedInTerminalAt != nil { ChatTerminalBanner(conversation: conversation) }
        if ChatLimit.shows(conversation, used: used) { limit }
        if let error = snapshot.error { errorNote(ChatErrorText.text(error, agent: conversation.agent)) }
    }

    private var limitText: String {
        let agent = ChatText.name(conversation.agent)
        guard ChatLimit.hit(conversation) else { return format("chat.limit.near", agent, Int(used ?? 0)) }
        return format("chat.limit.reached", agent)
    }

    private var limit: some View {
        let other = ChatConversationMoves.otherAgent(than: conversation.agent)
        return HStack(spacing: metrics.size(10)) {
            Text(verbatim: limitText)
                .font(metrics.font(size: 12.5))
                .foregroundStyle(theme[.fgMuted])
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                ChatTerminalActions.continueIn(other, from: conversation, pane: actions.pane, environment: environment)
            } label: {
                HStack(spacing: metrics.size(6)) {
                    AgentLogo(agent: other.rawValue, size: 13)
                    Text(verbatim: format("chat.more.continueIn", ChatText.name(other)))
                }
            }
            .buttonStyle(ChatBannerButtonStyle())
            .accessibilityIdentifier("chat.limit.continue")
        }
        .padding(.leading, metrics.size(12))
        .padding([.vertical, .trailing], metrics.size(6))
        .modifier(ChatCard(radius: metrics.radius(.md), stroke: .statusWaitingSoft))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.limit")
    }

    private func errorNote(_ error: String) -> some View {
        Text(verbatim: error)
            .font(metrics.font(size: 12.5))
            .foregroundStyle(theme[.fgMuted])
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, metrics.size(12))
            .padding(.trailing, metrics.size(10))
            .padding(.vertical, metrics.size(8))
            .modifier(ChatCard(radius: metrics.radius(.md), stroke: .statusOfflineSoft))
            .accessibilityIdentifier("chat.error")
    }
}

struct ChatBannerButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { ChatBannerButtonBody(label: configuration.label) }
}

private struct ChatBannerButtonBody<Content: View>: View {
    let label: Content
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        let lit = hovering && isEnabled
        let shape = RoundedRectangle(cornerRadius: metrics.size(6))
        label
            .font(metrics.font(size: 12))
            .foregroundStyle(theme[.fg])
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, metrics.size(10))
            .frame(height: metrics.size(28))
            .background(theme[.panelHover].opacity(lit ? 1 : 0), in: shape)
            .overlay(shape.strokeBorder(theme[lit ? .borderStrong : .borderSubtle], lineWidth: metrics.size(1)))
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.45)
            .onHover { hovering = $0 }
    }
}
