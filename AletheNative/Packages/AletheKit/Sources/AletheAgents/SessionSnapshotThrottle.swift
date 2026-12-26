import Foundation
import Synchronization

public final class SessionSnapshotThrottle: Sendable {
    public static let openCode = SessionSnapshotThrottle(maxAge: .seconds(15))

    private struct Entry: Sendable {
        var takenAt: ContinuousClock.Instant
        var sessions: [SessionSnapshot]
    }

    private let maxAge: Duration
    private let entries = Mutex<[String: Entry]>([:])

    public init(maxAge: Duration) {
        self.maxAge = maxAge
    }

    public func sessions(for key: String, now: ContinuousClock.Instant = .now,
                         load: () async -> [SessionSnapshot]) async -> [SessionSnapshot] {
        let fresh = entries.withLock { stored in
            stored[key].flatMap { $0.takenAt.duration(to: now) < maxAge ? $0.sessions : nil }
        }
        if let fresh { return fresh }
        let sessions = await load()
        entries.withLock { $0[key] = Entry(takenAt: now, sessions: sessions) }
        return sessions
    }
}
