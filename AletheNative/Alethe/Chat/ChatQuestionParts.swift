import AletheChat
import AletheDesign
import SwiftUI

struct ChatPlainButton: View {
    let label: Text
    var size: CGFloat = 12
    let action: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            label
                .font(metrics.font(size: size))
                .foregroundStyle(theme[hovering ? .fg : .fgMuted])
                .lineLimit(1)
                .fixedSize()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

struct ChatQuestionTab: View {
    let title: String
    let active: Bool
    let done: Bool
    let action: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: metrics.size(4)) {
                if done, !active { WebIcon("checkmark").webProfileSized(12) }
                Text(verbatim: title).font(metrics.font(size: 13, weight: active ? .medium : .regular))
            }
            .foregroundStyle(theme[active ? .fg : hovering ? .fgMuted : .fgFaint])
            .padding(.bottom, metrics.size(3))
            .overlay(alignment: .bottom) {
                theme[.fg].frame(height: metrics.size(1)).opacity(active ? 1 : 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

struct ChatQuestionPage: View {
    let question: ChatQuestion
    @Binding var answers: ChatQuestionAnswers
    let tight: Bool
    let onChoose: (String) -> Void
    let onSubmit: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(12)) {
            VStack(alignment: .leading, spacing: metrics.size(4)) {
                Text(verbatim: question.question)
                    .font(metrics.font(size: 15, weight: .semibold))
                    .foregroundStyle(theme[.fg])
                    .fixedSize(horizontal: false, vertical: true)
                Text(question.multiSelect ? "chat.question.pickMany" : "chat.question.pickOne")
                    .font(metrics.font(size: 12.5))
                    .foregroundStyle(theme[.fgFaint])
            }
            ChatClippedScroll(limit: 340) {
                VStack(alignment: .leading, spacing: metrics.size(2)) {
                    ForEach(question.options, id: \.label) { option in
                        ChatQuestionOptionRow(option: option, multiple: question.multiSelect, tight: tight,
                                              picked: answers.isPicked(option.label, in: question)) {
                            onChoose(option.label)
                        }
                    }
                }
            }
            if question.allowOther {
                TextField("", text: other)
                    .accessibilityLabel(Text("chat.question.other"))
                    .modifier(ChatFieldLook(height: 40, fontSize: 13,
                                            placeholder: other.wrappedValue.isEmpty ? "chat.question.other" : nil))
                    .onSubmit(onSubmit)
            }
        }
    }

    private var other: Binding<String> {
        Binding(get: { answers.other[question.id] ?? "" }, set: { answers.type($0, in: question) })
    }
}

struct ChatQuestionReview: View {
    let answers: ChatQuestionAnswers
    let onOpen: (Int) -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: metrics.size(16), verticalSpacing: metrics.size(8)) {
            ForEach(Array(answers.questions.enumerated()), id: \.element.id) { index, question in
                GridRow {
                    ChatPlainButton(label: Text(verbatim: name(question)), size: 13) { onOpen(index) }
                    Text(verbatim: given(question) ?? String(localized: "chat.question.unanswered"))
                        .font(metrics.font(size: 13))
                        .foregroundStyle(theme[given(question) == nil ? .statusWaiting : .fg])
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func name(_ question: ChatQuestion) -> String {
        question.header.isEmpty ? question.question : question.header
    }

    private func given(_ question: ChatQuestion) -> String? {
        guard answers.isAnswered(question) else { return nil }
        return answers.answers[question.id]?.joined(separator: ", ")
    }
}

private struct ChatQuestionOptionRow: View {
    let option: ChatQuestionOption
    let multiple: Bool
    let tight: Bool
    let picked: Bool
    let action: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: metrics.size(12)) {
                mark.padding(.top, metrics.size(1))
                VStack(alignment: .leading, spacing: metrics.size(2)) {
                    Text(verbatim: option.label)
                        .font(metrics.font(size: 13, weight: .medium))
                        .foregroundStyle(theme[.fg])
                    if !option.description.isEmpty {
                        Text(verbatim: option.description)
                            .font(metrics.font(size: 12.5))
                            .foregroundStyle(theme[.fgMuted])
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, metrics.size(tight ? 10 : 14))
            .padding(.vertical, metrics.size(tight ? 8 : 10))
            .background(theme[picked ? .panelHover : .panel].opacity(picked || hovering ? 1 : 0),
                        in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    private var mark: some View {
        let shape = RoundedRectangle(cornerRadius: metrics.size(multiple ? 5 : 9))
        return shape.fill(theme[.fg].opacity(picked ? 1 : 0))
            .overlay {
                if picked, multiple {
                    WebIcon("checkmark").webProfileSized(11).foregroundStyle(theme[.bg])
                } else if picked {
                    Circle().strokeBorder(theme[.bgElevated], lineWidth: metrics.size(3)).padding(metrics.size(1.5))
                }
            }
            .overlay(shape.strokeBorder(theme[picked ? .fg : .fgFaint], lineWidth: metrics.size(1.5)))
            .frame(width: metrics.size(18), height: metrics.size(18))
    }
}
