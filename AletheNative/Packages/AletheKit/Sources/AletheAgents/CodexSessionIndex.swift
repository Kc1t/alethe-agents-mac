import Foundation
import Synchronization

public final class CodexSessionIndex: Sendable {
    public struct Meta: Equatable, Sendable {
        public var id: String
        public var cwd: String
        public var isSubagent = false
    }

    public static let shared = CodexSessionIndex()
    public static let capacity = 4096

    private let entries = Mutex<[String: Meta]>([:])
    private let capacityLimit: Int

    public init(capacity: Int = CodexSessionIndex.capacity) {
        capacityLimit = capacity
    }

    public var count: Int { entries.withLock { $0.count } }

    public var isEmpty: Bool { entries.withLock { $0.isEmpty } }

    public func meta(atPath path: String, read: (String) -> Meta?) -> Meta? {
        if let known = entries.withLock({ $0[path] }) { return known }
        guard let meta = read(path) else { return nil }
        entries.withLock { stored in
            stored[path] = meta
            guard stored.count > capacityLimit, let oldest = stored.keys.min() else { return }
            stored.removeValue(forKey: oldest)
        }
        return meta
    }

    public func retain(under root: String, present: Set<String>) {
        let prefix = root.hasSuffix("/") ? root : root + "/"
        entries.withLock { stored in
            stored = stored.filter { !$0.key.hasPrefix(prefix) || present.contains($0.key) }
        }
    }
}
