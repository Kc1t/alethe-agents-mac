import AletheDesign
import AletheOrchestrator
import SwiftUI

private let tierKeys = [
    "cheap": "settings.playbooks.tier.cheap", "standard": "settings.playbooks.tier.standard",
    "strong": "settings.playbooks.tier.strong",
]

private let allLowKeys = [
    "ask": "settings.playbooks.allLow.ask", "run-cheapest": "settings.playbooks.allLow.runCheapest",
    "block": "settings.playbooks.allLow.block",
]

private struct PlaybooksCaption: View {
    let key: LocalizedStringKey
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        Text(key).font(metrics.font(size: 12, weight: .medium)).textCase(.uppercase)
            .tracking(metrics.size(0.48)).foregroundStyle(theme[.fgMuted])
    }
}

struct PlaybooksSpendRow: View {
    let model: PlaybooksEditorModel
    let draft: PlaybooksDraft
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(12)) {
            PlaybooksCaption(key: "settings.playbooks.spend")
            HStack(spacing: metrics.size(8)) {
                ForEach(draft.profiles) { profile in
                    Button { model.edit { $0.selectProfile(profile.id) } } label: {
                        HStack {
                            Text(verbatim: profile.name)
                            Image(systemName: "checkmark").opacity(profile.id == draft.activeProfile ? 1 : 0)
                        }
                        .frame(minWidth: metrics.size(96), minHeight: metrics.size(30))
                    }
                    .accessibilityIdentifier("settings.playbooks.profile.\(profile.id)")
                }
            }
            if let about = draft.profiles.first(where: { $0.id == draft.activeProfile })?.summary {
                Text(verbatim: about).font(metrics.font(size: 10)).foregroundStyle(theme[.fgMuted])
            }
            limits
            PlaybooksCaption(key: "settings.playbooks.inPractice")
            Text(verbatim: summary).font(metrics.font(size: 11)).fixedSize(horizontal: false, vertical: true)
        }
        .settingsRowSurface(.standalone)
    }

    private var limits: some View {
        VStack(alignment: .leading, spacing: metrics.size(12)) {
            PlaybooksCaption(key: "settings.playbooks.limits")
            HStack(alignment: .top, spacing: metrics.size(16)) {
                number("settings.playbooks.tokensLowAt", draft.limits.criticalThreshold) { value in
                    model.edit { $0.setLimit("criticalThreshold", value) }
                }
                number("settings.playbooks.stopAt", draft.limits.stopAt) { value in
                    model.edit { $0.setLimit("stopAt", value) }
                }
                number("settings.playbooks.budgetLowAt", draft.limits.budgetWarnAt) { value in
                    model.edit { $0.setBudgetWarnAt(value) }
                }
            }
            VStack(alignment: .leading, spacing: metrics.size(6)) {
                Text("settings.playbooks.whenAllLow").font(metrics.font(size: 11)).foregroundStyle(theme[.fgMuted])
                InterfaceSelect(selection: Binding { draft.limits.onBothCritical } set: { value in
                    model.edit { $0.setOnBothCritical(value) }
                }, options: PlaybooksDraft.allLow) { Text(LocalizedStringKey(allLowKeys[$0] ?? $0)) }
            }
        }
    }

    private var summary: String {
        let profile = draft.profiles.first { $0.id == draft.activeProfile }?.name ?? draft.activeProfile
        let limits = draft.limits
        let key = allLowKeys[limits.onBothCritical] ?? limits.onBothCritical
        let both = String(localized: String.LocalizationValue(key))
        return String(format: String(localized: "settings.playbooks.summary"), profile, limits.criticalThreshold,
                      limits.stopAt, both.lowercased())
    }

    private func number(
        _ key: LocalizedStringKey, _ value: Int, _ set: @escaping (Int) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: metrics.size(6)) {
            Text(key).font(metrics.font(size: 11)).foregroundStyle(theme[.fgMuted])
            TextField(value: Binding { value } set: { set($0) }, format: .number.grouping(.never)) { Text(key) }
                .modifier(ProjectGroupWebInput())
        }
        .frame(maxWidth: metrics.size(160), alignment: .leading)
    }
}

struct PlaybooksStepsRow: View {
    let model: PlaybooksEditorModel
    let draft: PlaybooksDraft
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    private var book: PlaybooksDraft.Book? { draft.books.first { $0.id == model.book } ?? draft.books.first }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(12)) {
            InterfaceSelect(selection: Binding { book?.id ?? "" } set: { model.book = $0 },
                            options: draft.books.map(\.id)) { id in
                Text(verbatim: draft.books.first { $0.id == id }?.name ?? id)
            }
            .accessibilityIdentifier("settings.playbooks.book")
            if let goal = book?.goal {
                Text(verbatim: goal).font(metrics.font(size: 10)).foregroundStyle(theme[.fgMuted])
            }
            ForEach(book?.steps ?? []) { step in
                if let book { stepView(step, in: book.id) }
            }
        }
        .settingsRowSurface(.standalone)
    }

    private func stepView(_ step: PlaybooksDraft.Step, in book: String) -> some View {
        VStack(alignment: .leading, spacing: metrics.size(8)) {
            HStack(spacing: metrics.size(8)) {
                Text(verbatim: step.title).font(metrics.font(size: 12, weight: .semibold))
                Text(step.isLead ? "settings.playbooks.leadStep" : "settings.playbooks.workerStep")
                    .font(metrics.font(size: 10)).foregroundStyle(theme[.fgMuted])
            }
            if let does = step.does {
                Text(verbatim: does).font(metrics.font(size: 10)).foregroundStyle(theme[.fgMuted])
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: metrics.size(16)) {
                Text("settings.playbooks.who").font(metrics.font(size: 11)).foregroundStyle(theme[.fgMuted])
                InterfaceSelect(selection: Binding { step.tier } set: { tier in
                    model.edit { $0.setTier(tier, book: book, step: step.id) }
                }, options: PlaybooksDraft.tiers) { Text(LocalizedStringKey(tierKeys[$0] ?? $0)) }
                .frame(maxWidth: metrics.size(160))
                Toggle(isOn: Binding { step.readOnly } set: { readOnly in
                    model.edit { $0.setReadOnly(readOnly, book: book, step: step.id) }
                }) { Text("settings.playbooks.readOnly") }
            }
        }
        .padding(.top, metrics.size(8))
        .overlay(alignment: .top) { theme[.border].frame(height: metrics.size(1)) }
        .accessibilityIdentifier("settings.playbooks.step.\(step.phase)")
    }
}
