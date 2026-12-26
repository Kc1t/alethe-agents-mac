import AletheModel
import AletheTerminal
import Foundation

@MainActor
final class TerminalSpawnQueue {
    static let bootChecks = 10
    static let bootCheckInterval: Duration = .seconds(1)

    private var state = SpawnQueueState<TabID>()
    private var starts: [TabID: (UUID) -> Void] = [:]
    private var tokens: [TabID: UUID] = [:]
    private var releases: [TabID: () -> Void] = [:]
    private var stopped = false
    private let availableMB: () -> Double

    init(availableMB: @escaping () -> Double = { SystemResources.memory().availableMB }) {
        self.availableMB = availableMB
    }

    var queued: Set<TabID> { state.queued }

    func isQueued(_ tab: TabID) -> Bool {
        state.queued.contains(tab)
    }

    func admit(_ tab: TabID, start: @escaping (UUID) -> Void) {
        guard !stopped else { return }
        if state.active.contains(tab) { finish(tab) }
        starts[tab] = start
        guard state.request(tab, availableMB: availableMB()) else { return }
        run(tab)
    }

    func onRelease(_ tab: TabID, cleanup: @escaping () -> Void) {
        releases[tab] = cleanup
    }

    func finish(_ tab: TabID, token: UUID? = nil) {
        if let token, tokens[tab] != token { return }
        tokens.removeValue(forKey: tab)
        releases.removeValue(forKey: tab)?()
        starts.removeValue(forKey: tab)
        for next in state.finish(tab, availableMB: availableMB()) { run(next) }
    }

    func stop() {
        stopped = true
        starts.removeAll()
    }

    private func run(_ tab: TabID) {
        guard !stopped, let start = starts.removeValue(forKey: tab) else {
            finish(tab)
            return
        }
        let token = UUID()
        tokens[tab] = token
        start(token)
    }
}
