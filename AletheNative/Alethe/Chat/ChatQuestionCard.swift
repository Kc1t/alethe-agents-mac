import AletheChat
import AletheDesign
import SwiftUI

struct ChatQuestionCard: View {
    let approval: ChatApproval
    let waiting: Int
    let isFocused: Bool
    let onAnswer: (ChatApprovalAnswer) -> Void
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.chatWidth) private var width
    @State private var answers: ChatQuestionAnswers
    @State private var page = 0
    @FocusState private var engaged: Bool

    init(approval: ChatApproval, waiting: Int, isFocused: Bool, onAnswer: @escaping (ChatApprovalAnswer) -> Void) {
        self.approval = approval
        self.waiting = waiting
        self.isFocused = isFocused
        self.onAnswer = onAnswer
        _answers = State(initialValue: ChatQuestionAnswers(questions: approval.questions ?? []))
    }

    private var current: ChatQuestion? { answers.question(on: page) }
    private var onLast: Bool { page == answers.lastPage }
    private var tight: Bool { width <= metrics.size(ChatLayout.tight + 24) }
    private var side: CGFloat { metrics.size(tight ? 12 : 16) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ChatQuestionHead(since: tight ? nil : approval.at, showsSince: !tight, waiting: waiting,
                             page: answers.hasReview ? page + 1 : nil, pages: answers.lastPage + 1)
                .padding(.horizontal, side)
                .padding(.vertical, metrics.size(12))
            ChatRule()
            if answers.hasReview { tabs }
            pageBody
                .padding(.horizontal, side)
                .padding(.top, metrics.size(14))
                .padding(.bottom, metrics.size(16))
            ChatRule()
            foot
        }
        .contentShape(Rectangle())
        .onTapGesture { engaged = true }
        .modifier(ChatCard())
        .focusable()
        .focusEffectDisabled()
        .focused($engaged)
        .onKeyPress(phases: .down, action: pressed)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: format("chat.question.title", ChatText.name(approval.agent))))
        .accessibilityIdentifier("chat.question")
    }

    private var tabs: some View {
        ScrollView(.horizontal) {
            HStack(spacing: metrics.size(18)) {
                ForEach(Array(answers.questions.enumerated()), id: \.element.id) { index, question in
                    ChatQuestionTab(title: name(question, index), active: page == index,
                                    done: answers.isAnswered(question)) { go(to: index) }
                }
                ChatQuestionTab(title: String(localized: "chat.question.review"),
                                active: page == answers.questions.count, done: false) {
                    go(to: answers.questions.count)
                }
            }
            .padding(.horizontal, side)
        }
        .scrollIndicators(.never)
        .padding(.top, metrics.size(12))
    }

    private func name(_ question: ChatQuestion, _ index: Int) -> String {
        question.header.isEmpty ? format("chat.question.number", index + 1) : question.header
    }

    @ViewBuilder private var pageBody: some View {
        if let current {
            ChatQuestionPage(question: current, answers: $answers, tight: tight,
                             onChoose: { choose($0, in: current) }, onSubmit: {
                                 if answers.isAnswered(current) { advance() }
                             })
                .id(current.id)
        } else {
            ChatQuestionReview(answers: answers, onOpen: go)
        }
    }

    private var foot: some View {
        HStack(spacing: metrics.size(8)) {
            ChatPlainButton(label: Text("chat.question.skip"), size: 13) { onAnswer(ChatApprovalChoices.skip) }
            Text(verbatim: tight ? "" : hint)
                .font(metrics.font(size: 12))
                .foregroundStyle(theme[.fgFaint])
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityHidden(true)
            if page > 0 {
                Button("chat.question.back") { go(to: page - 1) }
                    .buttonStyle(ChatButtonStyle(height: 34, fontSize: 13))
            }
            if !onLast {
                Button("chat.question.next") { go(to: page + 1) }
                    .buttonStyle(ChatButtonStyle(kind: .filled, height: 34, fontSize: 13))
                    .accessibilityIdentifier("chat.question.next")
            } else if answers.hasReview || current?.multiSelect == true || current?.allowOther == true {
                Button("chat.question.send") { onAnswer(answers.answer) }
                    .buttonStyle(ChatButtonStyle(kind: .filled, height: 34, fontSize: 13))
                    .disabled(!answers.isComplete)
                    .keyboardShortcut(isFocused ? KeyboardShortcut(.return, modifiers: .command) : nil)
                    .accessibilityIdentifier("chat.question.send")
            }
        }
        .padding(.horizontal, side)
        .padding(.vertical, metrics.size(12))
    }

    private var hint: String {
        var parts: [String] = []
        if let current {
            let count = min(9, current.options.count)
            let verb = current.multiSelect ? String(localized: "chat.question.keyToggle")
                : String(localized: "chat.question.keyPick")
            parts.append((count > 1 ? "1-\(count) " : "1 ") + verb)
        }
        if answers.hasReview {
            let verb: String.LocalizationValue = onLast ? "chat.question.keySend" : "chat.question.keyNext"
            parts.append("↵ " + String(localized: verb))
        }
        return parts.joined(separator: " · ")
    }

    private func pressed(_ press: KeyPress) -> KeyPress.Result {
        guard engaged, press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        if press.key == .rightArrow || press.key == .leftArrow {
            guard answers.hasReview else { return .ignored }
            go(to: page + (press.key == .rightArrow ? 1 : -1))
            return .handled
        }
        if press.key == .return, current.map(answers.isAnswered) ?? true {
            advance()
            return .handled
        }
        guard let current, let number = Int(press.characters), (1...9).contains(number),
              current.options.indices.contains(number - 1) else { return .ignored }
        choose(current.options[number - 1].label, in: current)
        return .handled
    }

    private func go(to next: Int) {
        page = answers.page(next)
        engaged = true
    }

    private func advance() {
        if page < answers.lastPage {
            go(to: page + 1)
        } else if answers.isComplete {
            onAnswer(answers.answer)
        }
    }

    private func choose(_ label: String, in question: ChatQuestion) {
        engaged = true
        if answers.choose(label, in: question) {
            onAnswer(answers.answer)
        } else if !question.multiSelect {
            go(to: page + 1)
        }
    }
}

private struct ChatQuestionHead: View {
    let since: Double?
    let showsSince: Bool
    let waiting: Int
    let page: Int?
    let pages: Int
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        HStack(spacing: metrics.size(8)) {
            Circle().fill(theme[.statusWaiting]).frame(width: metrics.size(8), height: metrics.size(8))
            Text("chat.question.needsYou")
                .font(metrics.font(size: 13, weight: .semibold))
                .foregroundStyle(theme[.fg])
                .fixedSize()
            if showsSince {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    Text(verbatim: "· " + waited(at: context.date))
                        .font(metrics.font(size: 12.5))
                        .foregroundStyle(theme[.fgFaint])
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: metrics.size(10)) {
                if waiting > 0 { Text(verbatim: format("chat.approval.more", waiting)) }
                if let page { Text(verbatim: format("chat.question.pageOf", page, pages)) }
            }
            .font(metrics.font(size: 12))
            .foregroundStyle(theme[.fgFaint])
            .fixedSize()
        }
    }

    private func waited(at date: Date) -> String {
        let minutes = since.map { Int(max(0, (date.timeIntervalSince1970 * 1_000 - $0) / 60_000)) } ?? 0
        return minutes > 0 ? format("chat.question.waitingFor", minutes) : String(localized: "chat.question.waitingNow")
    }
}
