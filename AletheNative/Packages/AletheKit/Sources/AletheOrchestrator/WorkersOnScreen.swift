import Foundation

public struct WorkersOnScreen: Sendable {
    public struct Step: Hashable, Sendable {
        public var open: [JobSnapshot]
        public var released: Set<String>
    }

    public private(set) var known: Set<String>?

    public init() {}

    public mutating func enable(_ enabled: Bool, current: [JobSnapshot]?) {
        known = enabled ? current.map { Set($0.map(\.id)) } : nil
    }

    public mutating func step(_ jobs: [JobSnapshot], enabled: Bool) -> Step {
        let released = Set(jobs.filter { $0.status == .released }.map(\.id))
        guard enabled else { return Step(open: [], released: released) }
        let opened = known.map { seen in
            jobs.filter { !seen.contains($0.id) && !$0.native && $0.status != .released }
        } ?? []
        known = Set(jobs.map(\.id))
        return Step(open: opened, released: released)
    }
}

public struct WorkerPlanProgress: Hashable, Sendable {
    public struct Step: Hashable, Sendable {
        public var text: String
        public var state: WorkerActivityItem.State?
    }

    public var steps: [Step]
    public var matched: Set<String>
    public var known: Bool

    public init(plan: [String], items: [WorkerActivityItem], finished: Bool) {
        let texts = plan.map(\.activityTrimmed).filter { !$0.isEmpty }
        let keys = Set(texts.map(Self.key))
        var reported: [String: WorkerActivityItem.State] = [:]
        var matched = Set<String>()
        for item in items where item.kind == .plan && keys.contains(Self.key(item.text)) {
            matched.insert(item.id)
            if let state = item.state { reported[Self.key(item.text)] = state }
        }
        steps = texts.map { Step(text: $0, state: reported[Self.key($0)] ?? (finished ? .done : nil)) }
        self.matched = matched
        known = finished || !reported.isEmpty
    }

    static func key(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    public static func lastLines(_ text: String, count: Int) -> [String] {
        Array(text.split(separator: "\n", omittingEmptySubsequences: false).map { String($0).activityTrimmedEnd }
            .filter { !$0.activityTrimmed.isEmpty }.suffix(count))
    }
}
