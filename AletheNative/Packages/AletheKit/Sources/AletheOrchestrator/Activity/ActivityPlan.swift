import AletheIntegrations
import Foundation

enum ActivityPlan {
    enum Step: Equatable {
        case pending, active, completed
    }

    private static let statuses: [String: Step] = [
        "completed": .completed, "inProgress": .active, "in_progress": .active,
    ]

    static func steps(_ list: OrderedJSON?, field: String) -> [(text: String, step: Step)] {
        (list?.arrayValue ?? []).compactMap { entry in
            guard let text = ActivityText.nonEmpty(entry.text(at: field).activityTrimmed) else { return nil }
            return (text: text, step: statuses[entry.text(at: "status")] ?? .pending)
        }
    }

    static func record(_ buffer: inout WorkerActivityBuffer, steps: [(text: String, step: Step)],
                       explanation: String?, now: UInt64) {
        guard let last = steps.last else { return }
        let done = steps.filter { $0.step == .completed }.count
        let current = steps.first { $0.step == .active } ?? steps.first { $0.step == .pending } ?? last
        let text = "\(done)/\(steps.count) · \(current.text)"
        let lines = steps.map { "\($0.step == .completed ? "✓" : "•") \($0.text)" }
        let detail = ([explanation].compactMap(\.self) + lines).joined(separator: "\n")
        buffer.upsert(ActivityLimits.planID, kind: .plan, now: now) { item in
            item.text = text
            item.detail = detail
        }
    }
}
