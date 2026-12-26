import AletheIntegrations
import Foundation

enum TurnBudget {
    static func stated(_ text: String, timeoutMs: UInt64?) -> String {
        guard let seconds = timeoutMs.map({ $0 / 1000 }), seconds > 0 else { return text }
        return "[Alethe] Time budget: \(seconds) s from now. Write your answer by \(seconds * 7 / 10) s; "
            + "anything not written when the budget ends is lost.\n\n" + text
    }

    static func stopped(_ job: Job, timeoutMs: UInt64) -> String {
        let notice = "worker passed its \(timeoutMs / 1000)s budget and was stopped"
        let written = writtenSoFar(job)
        return written.isEmpty ? notice : notice + ". What it had written by then:\n\n" + written
    }

    static func writtenSoFar(_ job: Job) -> String {
        let reply = job.reply.trimmingCharacters(in: .whitespacesAndNewlines)
        let report = job.report.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !reply.isEmpty else { return report }
        let kept = report.isEmpty || reply.contains(report) ? reply : report + "\n\n" + reply
        return orchestratorTail(kept, limit: OrchestratorLimits.replyLimit)
    }

    static func keptReport(_ job: Job) -> String {
        let reply = job.reply.trimmingCharacters(in: .whitespacesAndNewlines)
        return reply.isEmpty ? job.report : orchestratorTail(reply, limit: OrchestratorLimits.replyLimit)
    }
}

extension OrchestratorCore {
    func beginFirstTurn(_ job: inout Job) -> String {
        job.status = .running
        job.startedAt = Self.nowMs()
        job.endedAt = nil
        job.supersededBy = nil
        job.turn += 1
        let rules = (try? workerRulesBlock(named: job.rulesName)) ?? ((try? workerRulesBlock(named: nil)) ?? "")
        let task = job.inbox.isEmpty ? job.spec : job.inbox.removeFirst()
        return TurnBudget.stated(rules + task, timeoutMs: job.timeoutMs)
    }

    func beginNextTurn(_ jobID: String, onItsOwnBudget: Bool) {
        guard var job = jobs[jobID] else { return }
        job.status = .running
        job.outcome = nil
        job.endedAt = nil
        job.supersededBy = nil
        job.report = onItsOwnBudget ? "" : TurnBudget.keptReport(job)
        job.reply = ""
        if onItsOwnBudget { job.turn += 1 }
        jobs[jobID] = job
        slots.insert(jobID)
        if onItsOwnBudget { armBudget(jobID) }
    }

    func budgetWatchdog(for job: Job, generation: UInt64) -> Task<Void, Never>? {
        guard let timeoutMs = job.timeoutMs else { return nil }
        let jobID = job.id
        let turn = job.turn
        return Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(timeoutMs))
            guard !Task.isCancelled else { return }
            await self?.budgetRanOut(jobID, generation: generation, turn: turn, timeoutMs: timeoutMs)
        }
    }

    private func armBudget(_ jobID: String) {
        guard let job = jobs[jobID], let generation = workers[jobID]?.generation else { return }
        workers[jobID]?.watchdog?.cancel()
        workers[jobID]?.watchdog = budgetWatchdog(for: job, generation: generation)
    }

    private func budgetRanOut(_ jobID: String, generation: UInt64, turn: UInt64, timeoutMs: UInt64) {
        guard workers[jobID]?.generation == generation, let job = jobs[jobID], !job.settled, job.turn == turn else {
            return
        }
        if let interrupt = workers[jobID]?.codex?.interrupt() {
            writeToWorker(jobID, interrupt)
            syncRequestID(jobID)
        }
        finishTurn(jobID, status: .failed, outcome: "timeout", text: TurnBudget.stopped(job, timeoutMs: timeoutMs),
                   terminal: true)
    }

    private func releaseOldestParked() {
        var parked = parkedJobIDs
        while parked.count > OrchestratorLimits.parkedLimit {
            let oldest = parked.removeFirst()
            teardownWorker(oldest)
            jobs[oldest]?.status = .released
        }
    }

    func finishTurn(
        _ jobID: String,
        status: JobStatus,
        outcome: String?,
        text: String,
        terminal: Bool,
        announce: Bool = true
    ) {
        guard var job = jobs[jobID], !job.settled else { return }
        job.status = status
        if status == .failed, QueueLimit.detected(in: text + "\n" + job.reply) {
            var fitness = fitnessReadings[job.agent] ?? AgentFitness(worst: "limit", used: 100)
            fitness.rateLimited = true
            fitness.resetsAt = QueueLimit.reset(in: text + "\n" + job.reply)
                ?? fitness.resetsAt.flatMap { $0 > Date() ? $0 : nil }
            fitnessReadings[job.agent] = fitness
        }
        job.pending = nil
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { job.report = trimmed }
        job.outcome = outcome
        job.endedAt = Self.nowMs()
        job.activeTurnID = nil
        jobs[jobID] = job
        dequeueWithItsQuestion(jobID)
        slots.remove(jobID)
        if terminal { teardownWorker(jobID) }
        if announce { pushDelivery(kind: "worker_done", jobID: jobID, outcome: outcome, text: text) }

        if !terminal, !isShutDown, let next = nextTurnFromInbox(jobID) {
            beginNextTurn(jobID, onItsOwnBudget: announce)
            writeToWorker(jobID, next)
        } else {
            releaseOldestParked()
        }
        notify()
        persist()
        signal()
        drainQueue()
    }

    func nextTurnFromInbox(_ jobID: String) -> OrderedJSON? {
        guard var job = jobs[jobID], workers[jobID] != nil, job.threadID != nil, !job.inbox.isEmpty else { return nil }
        if job.agent == WorkerAgent.claude {
            let turn = ClaudeWorkerProtocol.nextTurn(&job)
            jobs[jobID] = job
            return turn
        }
        guard var session = workers[jobID]?.codex else { return nil }
        let text = job.inbox.removeFirst()
        guard let turn = try? session.startTurn(text) else { return nil }
        job.nextRequestID = session.nextRequestID
        jobs[jobID] = job
        workers[jobID]?.codex = session
        return turn
    }
}
