import Foundation

public struct ChatQuestionAnswers: Hashable, Sendable {
    public let questions: [ChatQuestion]
    public private(set) var picked: [String: [String]] = [:]
    public private(set) var other: [String: String] = [:]

    public init(questions: [ChatQuestion]) {
        self.questions = questions
    }

    public var hasReview: Bool { questions.count > 1 }

    public var answers: [String: [String]] {
        Dictionary(uniqueKeysWithValues: questions.map { question in
            let typed = (other[question.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return (question.id, (picked[question.id] ?? []) + (typed.isEmpty ? [] : [typed]))
        })
    }

    public var isComplete: Bool {
        let given = answers
        return questions.allSatisfy { !(given[$0.id] ?? []).isEmpty }
    }

    public func isAnswered(_ question: ChatQuestion) -> Bool {
        !(answers[question.id] ?? []).isEmpty
    }

    public var lastPage: Int { hasReview ? questions.count : max(0, questions.count - 1) }

    public func question(on page: Int) -> ChatQuestion? {
        questions.indices.contains(page) ? questions[page] : nil
    }

    public func page(_ page: Int) -> Int { max(0, min(lastPage, page)) }

    public var answer: ChatApprovalAnswer {
        ChatApprovalAnswer(decision: .allow, answers: answers)
    }

    public func isPicked(_ label: String, in question: ChatQuestion) -> Bool {
        (picked[question.id] ?? []).contains(label)
    }

    @discardableResult
    public mutating func choose(_ label: String, in question: ChatQuestion) -> Bool {
        guard question.multiSelect else {
            picked[question.id] = [label]
            other[question.id] = ""
            return !hasReview
        }
        var chosen = picked[question.id] ?? []
        if let position = chosen.firstIndex(of: label) {
            chosen.remove(at: position)
        } else {
            chosen.append(label)
        }
        picked[question.id] = chosen
        return false
    }

    public mutating func type(_ text: String, in question: ChatQuestion) {
        other[question.id] = text
        let typed = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if !question.multiSelect, typed { picked[question.id] = [] }
    }
}
