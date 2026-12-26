import AletheIntegrations
import Foundation

public struct CodexTurnEnd: Hashable, Sendable {
    public var status: JobStatus
    public var outcome: String
    public var summary: String
    public var terminal: Bool

    public init(status: JobStatus, outcome: String, summary: String, terminal: Bool = false) {
        self.status = status
        self.outcome = outcome
        self.summary = summary
        self.terminal = terminal
    }

    static func judge(method: String, params: OrderedJSONObject) -> (status: JobStatus, outcome: String) {
        let status = params["turn"]?.objectValue?["status"]?.stringValue
        if method == "turn/failed" || status == "failed" { return (.failed, "failed") }
        if status == "interrupted" { return (.cancelled, "interrupted") }
        return (.done, "succeeded")
    }

    static func finished(method: String, params: OrderedJSONObject, summary: String) -> CodexTurnEnd {
        let (status, outcome) = judge(method: method, params: params)
        let error = params["turn"]?.objectValue?["error"]?.objectValue?["message"]?.stringValue
        guard status == .failed, let error else {
            return CodexTurnEnd(status: status, outcome: outcome, summary: summary)
        }
        let said = summary.isEmpty ? "the turn failed: \(error)" : "the turn failed: \(error)\n\n\(summary)"
        return CodexTurnEnd(status: status, outcome: outcome, summary: said)
    }

    static func refused(_ error: OrderedJSON, starting: Bool) -> CodexTurnEnd {
        let reason = error.objectValue?["message"]?.stringValue ?? "no reason given"
        guard starting else {
            return CodexTurnEnd(status: .failed, outcome: "send-failed",
                                summary: "codex refused the next turn: \(reason)")
        }
        return CodexTurnEnd(status: .failed, outcome: "start-failed",
                            summary: "codex did not start the worker: \(reason)", terminal: true)
    }
}
