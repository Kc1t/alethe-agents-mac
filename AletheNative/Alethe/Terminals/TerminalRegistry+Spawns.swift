import AletheModel
import AletheTerminal
import Foundation

extension TerminalRegistry {
    func admitSpawn(_ tab: TabID, _ environment: AppEnvironment, start: @escaping () -> Void) {
        spawns.admit(tab) { [weak self, weak environment] token in
            guard let self, let (project, pane) = environment?.workspace?.document.paneHolding(tab), !pane.isDisabled,
                  !project.isArchived(pane), self.view(for: tab) == nil, !self.preparing.contains(tab) else {
                self?.spawns.finish(tab, token: token)
                return
            }
            start()
            self.releaseSpawnWhenBooted(tab, token: token)
        }
    }

    func isWaitingToStart(_ tab: TabID) -> Bool {
        preparing.contains(tab) || (view(for: tab) == nil && spawns.isQueued(tab))
    }

    func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    private func releaseSpawnWhenBooted(_ tab: TabID, token: UUID) {
        guard let tap = view(for: tab)?.tap else {
            spawns.finish(tab, token: token)
            return
        }
        let observer = tap.observeOutput { [weak self] _ in
            Task { @MainActor in self?.spawns.finish(tab, token: token) }
        }
        let timeout = Task { [weak self] in
            for _ in 0..<TerminalSpawnQueue.bootChecks {
                try? await Task.sleep(for: TerminalSpawnQueue.bootCheckInterval)
                guard !Task.isCancelled else { return }
                guard self?.states[tab] == .running else { break }
            }
            self?.spawns.finish(tab, token: token)
        }
        spawns.onRelease(tab) {
            tap.remove(observer)
            timeout.cancel()
        }
    }
}
