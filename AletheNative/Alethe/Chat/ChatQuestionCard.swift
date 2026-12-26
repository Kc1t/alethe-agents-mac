import AletheChat
import AletheDesign
import SwiftUI

struct ChatQuestionCard: View {
    let approval: ChatApproval
    let onAnswer: (ChatApprovalAnswer) -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var answers: ChatQuestionAnswers

    init(approval: ChatApproval, onAnswer: @escaping (ChatApprovalAnswer) -> Void) {
        self.approval = approval
        self.onAnswer = onAnswer
        _answers = State(initialValue: ChatQuestionAnswers(questions: approval.questions ?? []))
    }

    private var agentName: String { approval.agent == .codex ? "Codex" : "Claude" }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(.m)) {
            Text(verbatim: String(format: String(localized: "chat.question.title"), agentName))
                .font(metrics.font(.footnote).weight(.medium))
                .foregroundStyle(theme[.textPrimary])
            ForEach(answers.questions, id: \.id) { question in
                questionView(question)
            }
            HStack {
                Button("chat.question.skip") { onAnswer(ChatApprovalChoices.deny) }
                Spacer(minLength: 0)
                if answers.hasReview || answers.questions.contains(where: \.multiSelect) {
                    Button("chat.question.send") { onAnswer(answers.answer) }
                        .buttonStyle(.borderedProminent)
                        .disabled(!answers.isComplete)
                        .keyboardShortcut(.return, modifiers: .command)
                }
            }
            .controlSize(.small)
        }
        .padding(metrics.space(.m))
        .background(theme[.bgElevated], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
        .overlay(RoundedRectangle(cornerRadius: metrics.radius(.md)).stroke(theme[.borderAccent]))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.question")
    }

    private func questionView(_ question: ChatQuestion) -> some View {
        VStack(alignment: .leading, spacing: metrics.space(.xs)) {
            Text(verbatim: question.question)
                .font(metrics.font(.body))
                .foregroundStyle(theme[.textPrimary])
            Text(question.multiSelect ? "chat.question.pickMany" : "chat.question.pickOne")
                .font(metrics.font(.caption))
                .foregroundStyle(theme[.textTertiary])
            ForEach(question.options, id: \.label) { option in
                Button { choose(option.label, in: question) } label: {
                    Label {
                        Text(verbatim: Self.title(of: option))
                    } icon: {
                        Image(systemName: answers.isPicked(option.label, in: question)
                              ? "checkmark.circle.fill" : "circle")
                    }
                }
                .buttonStyle(.plain)
            }
            if question.allowOther {
                TextField("chat.question.other", text: otherBinding(question))
                    .textFieldStyle(.roundedBorder)
            }
        }
    }

    private static func title(of option: ChatQuestionOption) -> String {
        option.description.isEmpty ? option.label : "\(option.label): \(option.description)"
    }

    private func choose(_ label: String, in question: ChatQuestion) {
        guard answers.choose(label, in: question) else { return }
        onAnswer(answers.answer)
    }

    private func otherBinding(_ question: ChatQuestion) -> Binding<String> {
        Binding(get: { answers.other[question.id] ?? "" }, set: { answers.type($0, in: question) })
    }
}
