import AletheIntegrations
import Foundation

public struct AgentReport: Hashable, Sendable {
    public enum Status: String, CaseIterable, Sendable {
        case working, done, question, blocked
    }

    static let characterLimit = 2_000

    public var status: Status
    public var text: String
    public var writtenAt: Date

    public init(status: Status, text: String, writtenAt: Date = Date()) {
        self.status = status
        self.text = String(text.prefix(Self.characterLimit))
        self.writtenAt = writtenAt
    }

    public var outcome: AgentOutcome? { AgentOutcome(rawValue: status.rawValue) }

    var json: OrderedJSON {
        ["status": .string(status.rawValue), "text": .string(text), "at": .string(writtenAt.formatted(.iso8601))]
    }
}
