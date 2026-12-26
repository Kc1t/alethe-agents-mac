import AletheIntegrations
import Foundation

extension OrchestratorCore {
    func checkTool(_ arguments: OrderedJSONObject, planner: String?) async -> OrderedJSON {
        await check(
            wait: arguments["wait"]?.boolValue ?? false,
            untilAllSettled: arguments["untilAllSettled"]?.boolValue ?? true,
            timeoutMs: arguments["timeoutMs"]?.uint64Value ?? OrchestratorLimits.checkWaitMs,
            ack: arguments["ack"]?.uint64Value,
            planner: planner
        )
    }

    public func check(
        wait: Bool, untilAllSettled: Bool = true, timeoutMs: UInt64 = OrchestratorLimits.checkWaitMs,
        ack: UInt64? = nil, planner: String? = nil
    ) async -> OrderedJSON {
        if let ack {
            deliveries.removeAll { $0.sequence <= ack && Self.isVisible($0.plannerID, to: planner) }
        }
        if wait {
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .milliseconds(min(timeoutMs, OrchestratorLimits.checkWaitMs)))
            while busyCount(for: planner) > 0, !hasNews(for: planner, untilAllSettled: untilAllSettled),
                  clock.now < deadline, !Task.isCancelled {
                await waitForChange(until: deadline)
            }
        }
        var collected: [OrderedJSON] = []
        var lastSequence: UInt64?
        for index in deliveries.indices where Self.isVisible(deliveries[index].plannerID, to: planner) {
            collected.append(deliveries[index].json)
            deliveries[index].sent = true
            lastSequence = deliveries[index].sequence
        }
        let pending = busyCount(for: planner)
        return [
            "deliveries": .array(collected),
            "ack": .optional(lastSequence),
            "workersStillBusy": .integer(pending),
            "note": .string(checkNote(pending: pending, planner: planner)),
        ]
    }

    static func isVisible(_ owner: String?, to planner: String?) -> Bool {
        planner == nil || owner == planner
    }

    func busyCount(for planner: String?) -> Int {
        slots.union(queue).filter { Self.isVisible(jobs[$0]?.plannerID, to: planner) }.count
    }

    private func hasNews(for planner: String?, untilAllSettled: Bool) -> Bool {
        deliveries.contains { delivery in
            Self.isVisible(delivery.plannerID, to: planner) && !delivery.sent
                && (!untilAllSettled || delivery.kind == Delivery.blocked)
        }
    }

    private func checkNote(pending: Int, planner: String?) -> String {
        let blocked = slots.contains { jobID in
            jobs[jobID]?.status == .blocked && Self.isVisible(jobs[jobID]?.plannerID, to: planner)
        }
        if blocked {
            return "a worker is blocked on a question: answer it with alethe_answer, then call alethe_check again"
        }
        return pending > 0 ? "timed out with workers still running: call alethe_check again" : "every worker settled"
    }

    func delivery(kind: String, jobID: String, outcome: String?, text: String) -> Delivery {
        Delivery(sequence: deliverySequence, kind: kind, jobID: jobID, outcome: outcome, text: text,
                 plannerID: jobs[jobID]?.plannerID)
    }

    func announceQuestion(_ jobID: String) {
        if let job = jobs[jobID], job.status == .blocked, let ask = job.pending {
            pushDelivery(kind: Delivery.blocked, jobID: jobID, outcome: "blocked", text: Self.questionText(jobID, ask))
        }
        signal()
    }

    func dropQuestion(of jobID: String) {
        deliveries.removeAll { $0.kind == Delivery.blocked && $0.jobID == jobID }
    }

    func dequeueWithItsQuestion(_ jobID: String) {
        queue.removeAll { $0 == jobID }
        dropQuestion(of: jobID)
    }

    static func questionText(_ jobID: String, _ ask: OrderedJSON) -> String {
        let object = ask.objectValue ?? [:]
        func field(_ key: String) -> String? {
            object[key]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
        }
        let known = ["command": "to run `\(field("command") ?? "a command")`", "fileChange": "to change files"]
        let asks = known[field("kind") ?? ""]
            ?? "for more permissions: \((object["permissions"] ?? .null).compactRendered())"
        let place = field("cwd").map { " in \($0)" } ?? ""
        let reason = field("reason").map { " (\($0))" } ?? ""
        return "\(jobID) is blocked asking \(asks)\(place)\(reason). Answer with alethe_answer: accept, "
            + "acceptForSession, decline, or cancel to end its turn."
    }
}
