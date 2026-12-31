import Foundation

public enum HomeProjectOrder {
    public enum Status: Int, Sendable { case waiting, working, finished, idle }

    public struct Entry: Sendable, Equatable {
        public let id: ProjectID
        public let status: Status
        public let lastUsed: Double?

        public init(id: ProjectID, status: Status, lastUsed: Double?) {
            self.id = id
            self.status = status
            self.lastUsed = lastUsed
        }
    }

    public static func sorted(_ entries: [Entry]) -> [Entry] {
        entries.enumerated().sorted { left, right in
            let leftPriority = min(left.element.status.rawValue, Status.finished.rawValue)
            let rightPriority = min(right.element.status.rawValue, Status.finished.rawValue)
            if leftPriority != rightPriority { return leftPriority < rightPriority }
            let leftDate = left.element.lastUsed ?? 0
            let rightDate = right.element.lastUsed ?? 0
            if leftDate != rightDate { return leftDate > rightDate }
            return left.offset < right.offset
        }.map(\.element)
    }
}
