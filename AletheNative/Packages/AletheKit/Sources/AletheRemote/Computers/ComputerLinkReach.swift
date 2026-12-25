import Foundation
import Network

enum ComputerLinkReach {
    static let limit: Duration = .seconds(5)

    static func reaches(_ url: URL?, within limit: Duration = Self.limit) async -> Bool {
        guard let host = url?.host(), let number = url?.port, let exact = UInt16(exactly: number),
              let port = NWEndpoint.Port(rawValue: exact) else { return false }
        let connection = NWConnection(host: NWEndpoint.Host(host), port: port, using: .tcp)
        let answered = OnceFlag()
        defer { connection.cancel() }
        return await withCheckedContinuation { continuation in
            let finish = { @Sendable (reached: Bool) in
                if answered.claim() { continuation.resume(returning: reached) }
            }
            connection.stateUpdateHandler = { state in
                if case .ready = state { finish(true) }
                if case .waiting = state { finish(false) }
                if case .failed = state { finish(false) }
            }
            connection.start(queue: .global())
            Task {
                try? await Task.sleep(for: limit)
                finish(false)
            }
        }
    }
}
