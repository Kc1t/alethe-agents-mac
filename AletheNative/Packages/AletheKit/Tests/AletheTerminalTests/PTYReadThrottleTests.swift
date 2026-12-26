@testable import AletheTerminal
import Darwin
import Foundation
import Testing

@Suite struct PTYReadThrottleTests {
    @Test func readingPausesAboveTheLimitAndResumesOnceTheBacklogDrains() throws {
        var ends: [Int32] = [-1, -1]
        #expect(pipe(&ends) == 0)
        defer { ends.forEach { close($0) } }
        let source = DispatchSource.makeReadSource(fileDescriptor: ends[0])
        source.setEventHandler {}
        source.resume()
        defer { source.cancel() }
        var checks: [() -> Void] = []
        let throttle = PTYReadThrottle { checks.append($0) }
        defer { throttle.release() }
        var backlog = PTYReadThrottle.pauseAboveBytes - 1
        let measure = { backlog }
        let belowLimit = throttle.pauseIfBacklogged(source, backlog: measure)
        backlog = PTYReadThrottle.pauseAboveBytes
        let atLimit = throttle.pauseIfBacklogged(source, backlog: measure)
        let again = throttle.pauseIfBacklogged(source, backlog: measure)
        #expect(!belowLimit)
        #expect(atLimit)
        #expect(!again)
        #expect(checks.count == 1)
        backlog = PTYReadThrottle.resumeBelowBytes
        try #require(!checks.isEmpty)
        checks.removeFirst()()
        #expect(throttle.isPaused)
        backlog = PTYReadThrottle.resumeBelowBytes - 1
        try #require(!checks.isEmpty)
        checks.removeFirst()()
        #expect(!throttle.isPaused)
        #expect(checks.isEmpty)
    }
}
