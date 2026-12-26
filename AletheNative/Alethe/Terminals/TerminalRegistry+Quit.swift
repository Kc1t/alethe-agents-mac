import AletheTerminal
import Foundation

extension TerminalRegistry {
    static let quitGrace: Duration = .milliseconds(500)
    static let quitLimit: Duration = .seconds(4)

    func endAllForQuit() async {
        spawns.stop()
        let teardowns = states.keys.compactMap { view(for: $0)?.terminate() }
        terminateAll()
        await ProcessTreeTeardown.finish(teardowns, grace: Self.quitGrace, limit: Self.quitLimit)
    }
}
