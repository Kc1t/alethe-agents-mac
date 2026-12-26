import Foundation

public struct SpawnQueueState<ID: Hashable & Sendable>: Sendable {
    public static var maxConcurrent: Int { 3 }
    public static var minimumAvailableMB: Double { 400 }

    public private(set) var active: Set<ID> = []
    public private(set) var waiting: [ID] = []

    public init() {}

    public var queued: Set<ID> { active.union(waiting) }

    public mutating func request(_ id: ID, availableMB: Double) -> Bool {
        guard !active.contains(id), !waiting.contains(id) else { return false }
        guard Self.canStart(activeCount: active.count, availableMB: availableMB), waiting.isEmpty else {
            waiting.append(id)
            return false
        }
        active.insert(id)
        return true
    }

    public mutating func finish(_ id: ID, availableMB: Double) -> [ID] {
        active.remove(id)
        waiting.removeAll { $0 == id }
        var admitted: [ID] = []
        while let next = waiting.first, Self.canStart(activeCount: active.count, availableMB: availableMB) {
            waiting.removeFirst()
            active.insert(next)
            admitted.append(next)
        }
        return admitted
    }

    static func canStart(activeCount: Int, availableMB: Double) -> Bool {
        activeCount == 0 || (activeCount < maxConcurrent && availableMB >= minimumAvailableMB)
    }
}
