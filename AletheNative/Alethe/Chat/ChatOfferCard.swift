import AletheChat
import AletheDesign
import SwiftUI

struct ChatOfferCard: View {
    private static var showBrief: LocalizedStringKey { "chat.offer.showBrief" }
    private static var hideBrief: LocalizedStringKey { "chat.offer.hideBrief" }

    let offer: ChatOffer
    let context: ChatOrchestrationContext
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var showsBrief = false
    @State private var pressed = false
    @State private var linking = false

    private var answer: ChatOfferAnswer { ChatOffer.answer(offer.toolID, in: context.conversation) }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(10)) {
            if answer == .waiting {
                line(Text("chat.offer.fork"))
                suggested
                box
                if showsBrief { briefText }
            } else if case .opened(let id) = answer {
                line(opened(id))
            } else {
                line(Text("chat.offer.kept"))
            }
        }
        .padding(.top, metrics.size(6))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.offer")
    }

    private func line(_ content: some View) -> some View {
        HStack(spacing: metrics.size(10)) {
            theme[.borderStrong].frame(height: metrics.size(1))
            content.fixedSize()
            theme[.borderStrong].frame(height: metrics.size(1))
        }
        .font(metrics.monoFont(size: 11))
        .foregroundStyle(theme[.fgFaint])
    }

    private func opened(_ id: String) -> some View {
        HStack(spacing: metrics.size(10)) {
            Text("chat.offer.forked")
            Button { context.reveal(id) } label: {
                HStack(spacing: metrics.size(5)) {
                    AgentLogo(agent: (environment.contentPanes.chats.snapshots[id]?.conversation.agent
                            ?? offer.agent).rawValue, size: 11)
                    Text(verbatim: String(openedTitle(id).prefix(48)))
                    WebIcon("arrow.up.right").webProfileSized(11)
                }
                .foregroundStyle(theme[linking ? .fg : .fgMuted])
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { linking = $0 }
        }
    }

    private var suggested: some View {
        HStack(alignment: .top, spacing: metrics.size(9)) {
            AgentLogo(agent: context.conversation.agent.rawValue, size: 14).padding(.top, metrics.size(2))
            VStack(alignment: .leading, spacing: metrics.size(2)) {
                Text("\(Text(verbatim: suggestion).fontWeight(.medium).foregroundStyle(theme[.fg]))\(reason)")
                    .font(metrics.font(size: 12.5))
                    .foregroundStyle(theme[.fgMuted])
                Text(verbatim: saves).font(metrics.font(size: 11.5)).foregroundStyle(theme[.fgFaint])
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var box: some View {
        HStack(spacing: metrics.size(12)) {
            AgentLogo(agent: offer.agent.rawValue, size: 18)
                .frame(width: metrics.size(32), height: metrics.size(32))
                .background(theme[.panelHover], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
            VStack(alignment: .leading, spacing: metrics.size(1)) {
                Text(verbatim: headline)
                    .font(metrics.font(size: 13.5, weight: .medium))
                    .foregroundStyle(theme[.fg])
                HStack(spacing: metrics.size(8)) {
                    if !offer.title.isEmpty {
                        Text(verbatim: offer.title)
                            .font(metrics.font(size: 12))
                            .foregroundStyle(theme[.fgMuted])
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    ChatPlainButton(label: Text(showsBrief ? Self.hideBrief : Self.showBrief).underline()) {
                        showsBrief.toggle()
                    }
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: metrics.size(4)) {
                Button("chat.offer.dismiss") { respond(with: context.keepHere) }
                    .buttonStyle(ChatPillStyle())
                Button("chat.offer.accept") { respond(with: context.openBeside) }
                    .buttonStyle(ChatButtonStyle(kind: .filled, fontSize: 12.5))
            }
            .disabled(pressed)
        }
        .padding(.leading, metrics.size(12))
        .padding([.vertical, .trailing], metrics.size(10))
        .background(theme[.bgElevated], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
    }

    private var briefText: some View {
        ChatClippedScroll(limit: 180) {
            Text(verbatim: offer.brief)
                .font(metrics.monoFont(size: 11.5))
                .lineSpacing(metrics.size(3))
                .foregroundStyle(theme[.fgMuted])
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, metrics.size(12))
        .padding(.vertical, metrics.size(10))
        .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
    }

    private func respond(with action: @escaping @MainActor (ChatOffer) async -> Bool) {
        pressed = true
        let offer = offer
        Task { pressed = await action(offer) }
    }

    private var suggestion: String {
        format("chat.offer.suggestion", AgentLabels.name(for: context.conversation.agent.rawValue))
    }

    private var reason: Text { Text(verbatim: offer.reason.isEmpty ? "" : " · " + offer.reason) }

    private var saves: String {
        let brief = ChatTokens.short(Double(offer.briefTokens))
        guard let used = context.conversation.context?.used, used > 0 else {
            return String(format: String(localized: "chat.offer.savesBrief"), brief)
        }
        return String(format: String(localized: "chat.offer.saves"), ChatTokens.short(used), brief)
    }

    private var headline: String {
        guard offer.role.isEmpty else { return String(format: String(localized: "chat.offer.startRole"), offer.role) }
        return String(format: String(localized: "chat.offer.start"), AgentLabels.name(for: offer.agent.rawValue))
    }

    private func openedTitle(_ id: String) -> String {
        let title = environment.contentPanes.chats.snapshots[id]?.conversation.title ?? ""
        return title.isEmpty ? offer.title : title
    }
}

enum ChatTokens {
    static func short(_ value: Double) -> String {
        guard value >= 1_000 else { return String(Int(value.rounded())) }
        return String(format: "%.1fk", value / 1_000)
    }
}
