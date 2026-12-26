import AletheIntegrations
import Foundation

extension Job {
    public mutating func apply(_ event: CodexWorkerEvent) {
        if case .threadReady(let threadID) = event {
            self.threadID = threadID
        } else if case .turnStarted(let turnID) = event {
            activeTurnID = turnID
        } else if case .replyDelta(let delta) = event {
            reply = CodexWorkerSession.appendingReply(reply, delta)
        } else if case .report(let text) = event {
            report = text
        } else if case .planUpdated(let steps) = event {
            plan = steps
        } else if case .diffUpdated(let diff) = event {
            self.diff = diff.map(OrchestratorRetention.capDiff)
        } else if case .tokensUpdated(let tokens) = event {
            self.tokens = tokens
        } else if case .approvalRequested(let ask) = event {
            pending = ask.json
            status = .blocked
        } else if case .turnEnded = event {
            activeTurnID = nil
        } else if case .requestFailed = event {
        } else {
            preconditionFailure("Unhandled value")
        }
    }
}

extension CodexWorkerSession {
    public static func pump<Lines: AsyncSequence>(
        lines: Lines,
        handle: (String) async -> [OrderedJSON],
        write: (String) async throws -> Void
    ) async throws where Lines.Element == String {
        for try await line in lines {
            for message in await handle(line) {
                try await write(message.compactRendered())
            }
        }
    }
}
