import AletheIntegrations
import Foundation

public enum ActivityLimits {
    public static let maxItems = 300
    public static let maxBytes = 256 * 1024
    public static let textChars = 8_000
    public static let detailChars = 2_000
    public static let rawTailBytes = 16 * 1024
    public static let lineChars = 300
    public static let hintChars = 160
    public static let maxJobs = 32
    public static let flushEvery: Duration = .milliseconds(150)
    public static let planID = "plan"
}

public struct WorkerActivityItem: Hashable, Sendable, Identifiable {
    public enum Kind: String, Hashable, Sendable, CaseIterable {
        case message, reasoning, command, file, tool, plan, status, error
    }

    public enum State: String, Hashable, Sendable {
        case running, done, failed
    }

    public var id: String
    public var seq: UInt64
    public var at: UInt64
    public var kind: Kind
    public var text: String
    public var detail: String?
    public var state: State?
    public var exitCode: Int?

    public init(id: String, seq: UInt64, at: UInt64, kind: Kind, text: String = "", detail: String? = nil,
                state: State? = nil, exitCode: Int? = nil) {
        self.id = id
        self.seq = seq
        self.at = at
        self.kind = kind
        self.text = text
        self.detail = detail
        self.state = state
        self.exitCode = exitCode
    }

    var weight: Int { text.utf8.count + (detail?.utf8.count ?? 0) }

    mutating func trim() {
        if kind == .message || kind == .reasoning {
            ActivityText.keepTail(&text, ActivityLimits.textChars)
        } else {
            ActivityText.keepHead(&text, ActivityLimits.textChars)
        }
        guard var kept = detail else { return }
        ActivityText.keepTail(&kept, ActivityLimits.detailChars)
        detail = kept.isEmpty ? nil : kept
    }

    public var json: OrderedJSON {
        var object: OrderedJSONObject = [
            "id": .string(id), "seq": .unsigned(seq), "at": .unsigned(at), "kind": .string(kind.rawValue),
            "text": .string(text),
        ]
        object["detail"] = detail.map(OrderedJSON.string)
        object["state"] = state.map { .string($0.rawValue) }
        object["exitCode"] = exitCode.map(OrderedJSON.integer)
        return .object(object)
    }
}

public struct JobActivity: Hashable, Sendable {
    public var jobID: String
    public var items: [WorkerActivityItem]

    public init(jobID: String, items: [WorkerActivityItem] = []) {
        self.jobID = jobID
        self.items = items
    }

    public var json: OrderedJSON {
        ["jobId": .string(jobID), "items": .array(items.map(\.json))]
    }
}
