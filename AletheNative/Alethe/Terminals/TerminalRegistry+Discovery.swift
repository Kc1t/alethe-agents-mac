import AletheAgents
import AletheModel
import AletheTerminal
import AppKit
import Foundation
import Synchronization

extension TerminalRegistry {
    func findSession(for tab: TabID, kind: AgentKind, cwd: String, before: Set<String>,
                     executable: String?) async -> String? {
        let submitted = SubmittedLine()
        let tap = views[tab]?.tap
        let observer = tap?.observeInput { submitted.record($0) }
        defer {
            if let observer { tap?.remove(observer) }
        }
        return await SessionResume.discover(
            sleep: { try? await Task.sleep(for: $0) },
            isActive: { [weak self] in self?.views[tab].map(Self.isOnScreen) ?? false },
            woken: { submitted.consume() },
            attempt: { [weak self] in
                let sessions = await Task.detached {
                    await SessionResume.snapshot(kind, cwd: cwd, executable: executable)
                }.value
                return self?.claims.claimDiscovered(kind, cwd: cwd, before: before, sessions: sessions,
                                                    owner: tab.rawValue)?.id
            })
    }
}

extension TerminalRegistry {
    static func isOnScreen(_ view: TerminalPaneView) -> Bool {
        view.window != nil && !view.isHiddenOrHasHiddenAncestor
    }
}

private final class SubmittedLine: Sendable {
    private let pending = Mutex(false)

    func record(_ input: Data) {
        guard input.contains(UInt8(ascii: "\r")) || input.contains(UInt8(ascii: "\n")) else { return }
        pending.withLock { $0 = true }
    }

    func consume() -> Bool {
        pending.withLock { value in
            defer { value = false }
            return value
        }
    }
}
