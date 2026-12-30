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
    @FocusState private var noting: Bool

    private var agentName: String { ChatText.name(approval.agent) }
    private var isPlan: Bool { ChatApprovalChoices.isPlan(approval) }

    private var diffs: [ChatFileDiff] {
        guard approval.agent == .claude else { return [] }
        return ChatDiffSources.inputDiffs(tool: approval.tool, input: approval.input) ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(8)) {
            head
            if isPlan {
                plan
            } else if !diffs.isEmpty {
                ForEach(diffs, id: \.path) { ChatDiffView(diff: $0) }
            } else if !approval.detail.isEmpty {
                detail
            }
            actions
        }
        .padding(metrics.size(12))
        .modifier(ChatCard())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("chat.approval.title"))
        .accessibilityIdentifier("chat.approval")
    }

    private var plan: some View {
        ChatClippedScroll(limit: 320) {
            MarkdownBlocksView(blocks: ChatMarkdownCache.blocks(ChatApprovalChoices.planText(approval)))
                .environment(\.markdownChatStyle, true)
        }
        .padding(.horizontal, metrics.size(12))
        .padding(.vertical, metrics.size(4))
        .background(theme[.bg], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
    }

    private var detail: some View {
        ChatClippedScroll(limit: 140) {
            Text(verbatim: approval.detail)
                .font(metrics.monoFont(size: 11.5))
                .lineSpacing(metrics.size(3))
                .foregroundStyle(theme[.fg])
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, metrics.size(10))
        .padding(.vertical, metrics.size(8))
        .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
    }

    private var head: some View {
        HStack(spacing: metrics.size(8)) {
            WebIcon(isPlan ? "list.bullet.clipboard" : "exclamationmark.shield",
                    lucide: isPlan ? "clipboard-list" : "shield-question")
                .webProfileSized(15)
                .foregroundStyle(theme[isPlan ? .fgMuted : .statusWaiting])
            Text(verbatim: isPlan ? format("chat.plan.title", agentName)
                : format("chat.approval.asks", agentName, approval.tool))
                .font(metrics.font(size: 12.5, weight: .medium))
                .foregroundStyle(theme[.fg])
            Spacer(minLength: 0)
            if waiting > 0 {
                Text(verbatim: format("chat.approval.more", waiting))
                    .font(metrics.font(size: 11))
                    .foregroundStyle(theme[.fgFaint])
            }
        }
    }

    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: metrics.size(6)) {
                refuse
                Spacer(minLength: 0)
                accept
            }
            VStack(alignment: .leading, spacing: metrics.size(6)) {
                HStack(spacing: metrics.size(6)) { refuse }
                FlowLayout(spacing: metrics.size(6), lineSpacing: metrics.size(6), leading: true) { accept }
            }
        }
        .buttonStyle(ChatButtonStyle())
    }

    @ViewBuilder private var refuse: some View {
        if !isPlan { Button("chat.approval.deny") { onAnswer(ChatApprovalChoices.deny) } }
        if note == nil {
            Button("chat.approval.denyWithNote") {
                note = ""
                noting = true
            }
            .buttonStyle(ChatButtonStyle(kind: .quiet))
        } else {
            noteField
        }
    }

    @ViewBuilder private var accept: some View {
        if isPlan {
            Button("chat.plan.keepPlanning") { onAnswer(ChatApprovalChoices.keepPlanning) }
            Button("chat.plan.approveAsk") { onAnswer(ChatApprovalChoices.approvePlanAsking) }
        } else if ChatApprovalChoices.offersSession(approval) {
            Button("chat.approval.allowSession") { onAnswer(ChatApprovalChoices.allowSession) }
        }
        Button(isPlan ? "chat.plan.approve" : "chat.approval.allow") {
            onAnswer(isPlan ? ChatApprovalChoices.approvePlan : ChatApprovalChoices.allow)
        }
        .buttonStyle(ChatButtonStyle(kind: .filled))
        .keyboardShortcut(isFocused ? KeyboardShortcut(.return, modifiers: .command) : nil)
        .accessibilityIdentifier("chat.approval.allow")
    }

    private var noteField: some View {
        TextField("", text: Binding(get: { note ?? "" }, set: { note = $0 }))
            .accessibilityLabel(Text("chat.approval.notePlaceholder"))
            .focused($noting)
            .modifier(ChatFieldLook(height: 28, fontSize: 12,
                                    placeholder: (note ?? "").isEmpty ? "chat.approval.notePlaceholder" : nil,
                                    stroke: .borderStrong, focusStroke: .fgFaint))
            .frame(minWidth: metrics.size(160), maxWidth: .infinity)
            .onSubmit(denyWithNote)
            .onExitCommand { note = nil }
            .onAppear { noting = true }
    }

    private func denyWithNote() {
        let typed = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        onAnswer(ChatApprovalChoices.deny(note: typed))
    }
}

struct ChatFieldLook: ViewModifier {
    let height: CGFloat
    let fontSize: CGFloat
    var placeholder: LocalizedStringKey?
    var stroke = ThemeToken.borderSubtle
    var focusStroke = ThemeToken.borderStrong
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: metrics.radius(.md))
        content
            .textFieldStyle(.plain)
            .font(metrics.font(size: fontSize))
            .foregroundStyle(theme[.fg])
            .focused($focused)
            .background(alignment: .leading) {
                if let placeholder {
                    Text(placeholder)
                        .font(metrics.font(size: fontSize))
                        .foregroundStyle(theme[.fgFaint])
                        .lineLimit(1)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, metrics.size(height > 30 ? 14 : 10))
            .frame(height: metrics.size(height))
            .background(theme[.bg], in: shape)
            .overlay(shape.strokeBorder(theme[focused ? focusStroke : stroke], lineWidth: metrics.size(1)))
    }
}
