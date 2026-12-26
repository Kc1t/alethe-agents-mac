import AletheFoundation
import AletheModel
import AppKit
import Observation
import Synchronization

@Observable
@MainActor
final class UIStallWatcher {
    static let logEvery: TimeInterval = 60

    private(set) var stall: UIStall?
    @ObservationIgnored private var monitor = UIStallMonitor(startedAt: UIStallWatcher.now)
    @ObservationIgnored private let meter = SharedOutputMeter()
    @ObservationIgnored private var lastLoggedAt = -TimeInterval.infinity

    nonisolated static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private var windowHidden: Bool {
        let app = NSApplication.shared
        return app.isHidden || !app.windows.contains { $0.isVisible && $0.occlusionState.contains(.visible) }
    }

    func run(relay: TerminalOutputRelay) async {
        let meter = meter
        let id = relay.observe { event in
            if case .data(let tab, let data) = event {
                meter.state.withLock { $0.record(data.count, from: tab, at: UIStallWatcher.now) }
            }
        }
        defer { relay.remove(id) }
        monitor = UIStallMonitor(startedAt: Self.now)
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(Int(UIStallMonitor.tick * 1000)))
            let now = Self.now
            let found = monitor.tick(at: now, hidden: windowHidden) {
                meter.state.withLock { $0.busiest(at: now) }
            }
            if let found { note(found) }
            let shown = monitor.current(at: now)
            if shown != stall { stall = shown }
        }
    }

    private func note(_ found: UIStall) {
        guard found.at - lastLoggedAt >= Self.logEvery else { return }
        lastLoggedAt = found.at
        let cause = found.flooding.map { "flooding=\($0.tab.rawValue) bytes_per_s=\(Int($0.bytesPerSecond))" }
        AppLog.info(.app, "ui.stall ms=\(Int(found.duration * 1000)) \(cause ?? "flooding=none")")
    }
}

final class SharedOutputMeter: Sendable {
    let state = Mutex(TerminalOutputMeter())
}
