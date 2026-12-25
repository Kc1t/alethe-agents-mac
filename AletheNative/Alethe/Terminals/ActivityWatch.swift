import AletheAgents
import AletheModel
import AletheTerminal
import Foundation

final class ActivityWatch: @unchecked Sendable {
    private let lock = NSLock()
    private var monitor = ActivityMonitor()
    private var draft = TypedDraft()
    private var question: String?
    private let tap: TerminalIOTap
    private var observers: [UUID] = []
    private let endsTurns: Bool
    private let report: @Sendable (AgentActivity) -> Void

    init(tap: TerminalIOTap, endsTurns: Bool, report: @escaping @Sendable (AgentActivity) -> Void) {
        self.tap = tap
        self.endsTurns = endsTurns
        self.report = report
        observers.append(tap.observeInput { [weak self] data in
            guard let self else { return }
            let now = Date().timeIntervalSinceReferenceDate
            let text = Self.text(data)
            let next = self.lock.withLock {
                self.draft.input(text, at: now)
                return self.monitor.input(text, at: now)
            }
            if let next { self.report(next) }
        })
        observers.append(tap.observeOutput { [weak self] data in
            guard let self else { return }
            let now = Date().timeIntervalSinceReferenceDate
            self.lock.withLock { self.monitor.output(Self.text(data), at: now) }
        })
    }

    var isBeingTyped: Bool {
        let now = Date().timeIntervalSinceReferenceDate
        return lock.withLock { draft.isOpen(at: now) }
    }

    var hasUnsentText: Bool { lock.withLock { draft.hasText } }

    func next(_ event: AgentHookEvent, after current: AgentActivity?) -> AgentActivity? {
        lock.withLock {
            let next = event.activity(after: current, asked: question)
            if let next { question = next == .needsInput ? event.message : nil }
            return next
        }
    }

    func tick() {
        guard endsTurns else { return }
        let now = Date().timeIntervalSinceReferenceDate
        if let next = lock.withLock({ monitor.tick(at: now) }) { report(next) }
    }

    private static func text(_ data: Data) -> String {
        String(bytes: data, encoding: .utf8) ?? String(bytes: data, encoding: .isoLatin1) ?? ""
    }

    func stop() {
        for id in observers { tap.remove(id) }
    }
}

extension TerminalRegistry {
    func isBeingTyped(_ tab: TabID) -> Bool { watches[tab]?.isBeingTyped == true }

    func mayType(into tab: TabID, isFirst: Bool) -> Bool {
        guard states[tab] == .running, activity[tab] != .needsInput,
              !AgentQuestion.isOpen(on: view(for: tab)?.viewportText() ?? "") else { return false }
        return isFirst ? activity[tab] != .working && !isBeingTyped(tab) : watches[tab]?.hasUnsentText != true
    }
}
