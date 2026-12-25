@testable import AletheRemote
import Foundation
import Network
import Testing

@Suite struct ComputerLinkReachTests {
    @Test func aComputerThatIsOffIsGivenUpOnAtTheLimit() async throws {
        let started = ContinuousClock.now
        #expect(await !ComputerLinkReach.reaches(URL(string: "http://192.0.2.1:9340"), within: .seconds(1)))
        #expect(ContinuousClock.now - started < .seconds(4))
    }

    @Test func aClosedPortIsToldAtOnce() async throws {
        let started = ContinuousClock.now
        #expect(await !ComputerLinkReach.reaches(URL(string: "http://127.0.0.1:1"), within: .seconds(20)))
        #expect(ContinuousClock.now - started < .seconds(5))
    }

    @Test func aListeningComputerIsReached() async throws {
        let listener = try NWListener(using: .tcp, on: .any)
        listener.newConnectionHandler = { $0.cancel() }
        let port = await withCheckedContinuation { continuation in
            listener.stateUpdateHandler = { [weak listener] state in
                if case .ready = state { continuation.resume(returning: listener?.port?.rawValue ?? 0) }
            }
            listener.start(queue: .global())
        }
        #expect(await ComputerLinkReach.reaches(URL(string: "http://127.0.0.1:\(port)/api"), within: .seconds(5)))
        listener.cancel()
    }

    @Test func anAddressWithoutAPortIsNotTried() async {
        #expect(await !ComputerLinkReach.reaches(URL(string: "http://127.0.0.1")))
        #expect(await !ComputerLinkReach.reaches(nil))
    }
}
