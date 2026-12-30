import AletheChat
import AletheDesign
import SwiftUI

struct ChatHandoffNote: View {
    let handoff: ChatHandoff
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatActions) private var actions

    var body: some View {
        FlowLayout(spacing: metrics.size(6), lineSpacing: metrics.size(6), leading: true) {
            AgentLogo(agent: handoff.fromAgent.rawValue, size: 14)
            Text(verbatim: format(handoff.delivered == true ? "chat.handoff.sent" : "chat.handoff.pending",
                                  ChatText.name(handoff.fromAgent)))
                .font(metrics.font(size: 12))
                .foregroundStyle(theme[.fgMuted])
            Button { actions.openSource?(handoff.fromId) } label: {
                Text(verbatim: handoff.fromTitle)
                    .font(metrics.font(size: 12, weight: .medium))
                    .underline(color: theme[.borderStrong])
                    .foregroundStyle(theme[.fg])
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, metrics.size(12))
        .padding(.vertical, metrics.size(8))
        .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.handoff")
    }
}

struct ChatJumpStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { ChatJumpBody(label: configuration.label) }
}

private struct ChatJumpBody<Content: View>: View {
    let label: Content
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var hovering = false

    var body: some View {
        let shadow = theme.shadow(.md)
        label
            .foregroundStyle(theme[hovering ? .fg : .fgMuted])
            .padding(.horizontal, metrics.size(9))
            .frame(height: metrics.size(32))
            .background(theme[.bgElevated], in: Capsule())
            .overlay(Capsule().strokeBorder(theme[.borderSubtle], lineWidth: metrics.size(1)))
            .shadow(color: shadow.color.color, radius: metrics.size(shadow.blur / 2), y: metrics.size(shadow.y))
            .contentShape(Capsule())
            .onHover { hovering = $0 }
    }
}

struct ChatGreetingView: View {
    let agent: ChatAgent
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let part = hour >= 5 && hour < 12 ? String(localized: "home.greeting.morning")
            : hour >= 12 && hour < 18 ? String(localized: "home.greeting.afternoon")
            : String(localized: "home.greeting.evening")
        let name = environment.webDisplayName.split(separator: " ").first.map(String.init) ?? ""
        return name.isEmpty ? part : "\(part), \(name)."
    }

    var body: some View {
        VStack(spacing: metrics.size(6)) {
            AgentLogo(agent: agent.rawValue, size: 44)
            Text(verbatim: greeting)
                .font(metrics.font(size: 22, weight: .semibold))
                .foregroundStyle(theme[.fg])
                .padding(.top, metrics.size(14))
            Text("chat.empty.title")
                .font(metrics.font(size: 13.5))
                .foregroundStyle(theme[.fgFaint])
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, metrics.size(28))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }
}
