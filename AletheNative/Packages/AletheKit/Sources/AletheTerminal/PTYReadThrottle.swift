import Foundation

final class PTYReadThrottle: @unchecked Sendable {
    static let pauseAboveBytes = 2 << 20
    static let resumeBelowBytes = 512 << 10
    static let checkInterval: Duration = .milliseconds(20)

    private let schedule: (@escaping @Sendable () -> Void) -> Void
    private var source: DispatchSourceRead?
    private var backlog: () -> Int = { 0 }

    init(schedule: @escaping (@escaping @Sendable () -> Void) -> Void) {
        self.schedule = schedule
    }

    var isPaused: Bool { source != nil }

    func pauseIfBacklogged(_ reading: DispatchSourceRead?, backlog: (() -> Int)?) -> Bool {
        guard source == nil, let reading, let backlog, backlog() >= Self.pauseAboveBytes else { return false }
        self.backlog = backlog
        reading.suspend()
        source = reading
        scheduleCheck()
        return true
    }

    func release() {
        source?.resume()
        source = nil
    }

    private func scheduleCheck() {
        schedule { [weak self] in self?.resumeWhenDrained() }
    }

    private func resumeWhenDrained() {
        guard source != nil else { return }
        guard backlog() < Self.resumeBelowBytes else {
            scheduleCheck()
            return
        }
        release()
    }
}
