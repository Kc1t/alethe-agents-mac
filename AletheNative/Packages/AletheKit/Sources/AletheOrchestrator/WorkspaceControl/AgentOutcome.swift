import AletheAgents
import AletheIntegrations

public enum AgentOutcome: String, Sendable {
    case done, question, blocked, stopped, closed, unreachable
    case turnOver = "turn_over"
    case needsPerson = "needs_person"

    private static let phrases: [AgentOutcome: String] = [
        .done: "is done",
        .question: "has a question for you",
        .blocked: "is blocked",
        .stopped: "stopped running",
        .closed: "was closed",
        .unreachable: "cannot be reached",
        .turnOver: "ended its turn",
        .needsPerson: "is waiting for the person's answer",
    ]

    var phrase: String { Self.phrases[self] ?? rawValue }
}

struct AgentNews: Sendable {
    var outcome: AgentOutcome
    var place: String
    var detail: OrderedJSONObject?
}

enum AgentNotice {
    private static let nameLimit = 60

    static func text(_ news: [(terminal: String, news: AgentNews)]) -> String {
        let lines = news.map { "- the agent in \($0.news.place) (\(name($0.terminal))) \($0.news.outcome.phrase)" }
        return (["[Automatic notice from Alethe, not typed by the person] News from agents you put to work:"] + lines
            + ["Call alethe_wait to read it, then carry on."]).joined(separator: "\n")
    }

    static func signed(_ message: String, project: String?) -> String {
        let sender = project.map { "the agent in \"\(name($0))\"" } ?? "an agent on a linked computer"
        return message + MessageSignature.opening + "\(sender), on the person's behalf. Before you end your turn, call the "
            + "alethe_report tool with done, question or blocked and a line or two; "
            + "if you do not have that tool, just end your turn. "
            + "The answer to a question arrives as your next message.]"
    }

    static func name(_ text: String) -> String {
        let line = text.unicodeScalars.map { $0.value < 0x20 || $0.value == 0x7F ? " " : String($0) }.joined()
        return String(line.prefix(nameLimit))
    }
}
