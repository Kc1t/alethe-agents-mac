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

    private var answer: ChatOfferAnswer { ChatOffer.answer(offer.toolID, in: context.conversation) }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(.s)) {
            if answer == .waiting {
                waiting
            } else {
                answered
            }
        }
        .font(metrics.font(.caption))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.offer")
    }

    @ViewBuilder
    private var answered: some View {
        if case .opened(let id) = answer {
            HStack(spacing: metrics.space(.xs)) {
                Text("chat.offer.forked").foregroundStyle(theme[.textTertiary])
                Button { context.reveal(id) } label: {
                    Label { Text(verbatim: openedTitle(id)) } icon: { Image(systemName: "arrow.up.right") }
                }
                .buttonStyle(.link)
            }
        } else {
            Text("chat.offer.kept").foregroundStyle(theme[.textTertiary])
        }
    }

    private var waiting: some View {
        VStack(alignment: .leading, spacing: metrics.space(.s)) {
            Text("chat.offer.fork").foregroundStyle(theme[.textTertiary])
            HStack(alignment: .top, spacing: metrics.space(.s)) {
                AgentLogo(agent: context.conversation.agent.rawValue, size: 14)
                VStack(alignment: .leading, spacing: metrics.space(.xxs)) {
                    Text(verbatim: suggestion).foregroundStyle(theme[.textPrimary])
                    Text(verbatim: saves).foregroundStyle(theme[.textTertiary])
                }
            }
            offerRow
            if showsBrief { briefText }
        }
    }

    private var offerRow: some View {
        HStack(spacing: metrics.space(.s)) {
            AgentLogo(agent: offer.agent.rawValue, size: 18)
            VStack(alignment: .leading, spacing: metrics.space(.xxs)) {
                Text(verbatim: headline).foregroundStyle(theme[.textPrimary])
                HStack(spacing: metrics.space(.s)) {
                    if !offer.title.isEmpty { Text(verbatim: offer.title).foregroundStyle(theme[.textSecondary]) }
                    Button(showsBrief ? Self.hideBrief : Self.showBrief) { showsBrief.toggle() }
                        .buttonStyle(.link)
                }
            }
            Spacer(minLength: metrics.space(.s))
            Button("chat.offer.dismiss") { respond(with: context.keepHere) }
                .disabled(pressed || context.busy)
            Button("chat.offer.accept") { respond(with: context.openBeside) }
                .buttonStyle(.borderedProminent)
                .disabled(pressed || context.busy)
        }
        .padding(metrics.space(.s))
        .background(theme[.panel], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
        .overlay(RoundedRectangle(cornerRadius: metrics.radius(.md)).stroke(theme[.borderSubtle]))
    }

    private var briefText: some View {
        Text(verbatim: offer.brief)
            .font(metrics.font(.caption).monospaced())
            .foregroundStyle(theme[.textSecondary])
            .textSelection(.enabled)
            .padding(metrics.space(.s))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
    }

    private func respond(with action: @escaping @MainActor (ChatOffer) async -> Bool) {
        pressed = true
        let offer = offer
        Task { pressed = await action(offer) }
    }

    private var suggestion: String {
        let agent = AgentLabels.name(for: context.conversation.agent.rawValue)
        let line = String(format: String(localized: "chat.offer.suggestion"), agent)
        return offer.reason.isEmpty ? line : line + " · " + offer.reason
    }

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
