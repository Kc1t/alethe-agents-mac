import AletheChat
import AletheDesign
import AletheDocuments
import SwiftUI

struct ChatApprovalCard: View {
    let approval: ChatApproval
    let waiting: Int
    let isFocused: Bool
    let onAnswer: (ChatApprovalAnswer) -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var note: String?

    private var agentName: String { approval.agent == .codex ? "Codex" : "Claude" }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(.s)) {
            head
            if ChatApprovalChoices.isPlan(approval) {
                MarkdownBlocksView(blocks: MarkdownBlocks.parse(ChatApprovalChoices.planText(approval)))
            } else {
                Text(verbatim: approval.detail)
                    .font(metrics.font(.caption).monospaced())
                    .foregroundStyle(theme[.textSecondary])
                    .textSelection(.enabled)
                    .lineLimit(12)
            }
            if let note {
                TextField("chat.approval.notePlaceholder", text: Binding(get: { note }, set: { self.note = $0 }))
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(denyWithNote)
                    .onExitCommand { self.note = nil }
            }
            actions
        }
        .padding(metrics.space(.m))
        .background(theme[.bgElevated], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
        .overlay(RoundedRectangle(cornerRadius: metrics.radius(.md)).stroke(theme[.borderAccent]))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("chat.approval.title"))
        .accessibilityIdentifier("chat.approval")
    }

    private var head: some View {
        HStack(spacing: metrics.space(.s)) {
            Image(systemName: ChatApprovalChoices.isPlan(approval) ? "list.clipboard" : "questionmark.diamond")
            title
                .font(metrics.font(.footnote).weight(.medium))
            Spacer(minLength: 0)
            if waiting > 0 {
                Text(verbatim: String(format: String(localized: "chat.approval.more"), waiting))
                    .font(metrics.font(.caption))
                    .foregroundStyle(theme[.textTertiary])
            }
        }
        .foregroundStyle(theme[.textPrimary])
    }

    private var title: Text {
        guard ChatApprovalChoices.isPlan(approval) else {
            return Text(verbatim: String(format: String(localized: "chat.approval.asks"), agentName, approval.tool))
        }
        return Text(verbatim: String(format: String(localized: "chat.plan.title"), agentName))
    }

    private var actions: some View {
        HStack(spacing: metrics.space(.s)) {
            if ChatApprovalChoices.isPlan(approval) {
                Button("chat.approval.denyWithNote") { note = "" }.buttonStyle(.link)
                Spacer(minLength: 0)
                Button("chat.plan.keepPlanning") { onAnswer(ChatApprovalChoices.keepPlanning) }
                Button("chat.plan.approveAsk") { onAnswer(ChatApprovalChoices.approvePlanAsking) }
                Button("chat.plan.approve") { onAnswer(ChatApprovalChoices.approvePlan) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(isFocused ? KeyboardShortcut(.return, modifiers: .command) : nil)
            } else {
                Button("chat.approval.deny") { onAnswer(ChatApprovalChoices.deny) }
                Button("chat.approval.denyWithNote") { note = "" }.buttonStyle(.link)
                Spacer(minLength: 0)
                if ChatApprovalChoices.offersSession(approval) {
                    Button("chat.approval.allowSession") { onAnswer(ChatApprovalChoices.allowSession) }
                }
                Button("chat.approval.allow") { onAnswer(ChatApprovalChoices.allow) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(isFocused ? KeyboardShortcut(.return, modifiers: .command) : nil)
                    .accessibilityIdentifier("chat.approval.allow")
            }
        }
        .controlSize(.small)
    }

    private func denyWithNote() {
        let typed = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        onAnswer(ChatApprovalChoices.deny(note: typed))
    }
}
