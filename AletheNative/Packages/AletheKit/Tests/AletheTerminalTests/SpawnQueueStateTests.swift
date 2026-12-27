@testable import AletheTerminal
import Foundation
import Testing

@Suite struct SpawnQueueStateTests {
    private static let plenty = 8_000.0

    @Test func atMostThreeStartAndTheRestWaitInOrder() {
        var queue = SpawnQueueState<Int>()
        let started = (1...6).filter { queue.request($0, availableMB: Self.plenty) }
        #expect(started == [1, 2, 3])
        #expect(queue.waiting == [4, 5, 6])
        #expect(queue.finish(2, availableMB: Self.plenty) == [4])
        #expect(queue.finish(1, availableMB: Self.plenty) == [5])
        #expect(queue.active == [3, 4, 5])
    }

    @Test func aCancelledWaiterNeverStarts() {
        var queue = SpawnQueueState<Int>()
        _ = (1...5).map { queue.request($0, availableMB: Self.plenty) }
        #expect(queue.finish(4, availableMB: Self.plenty).isEmpty)
        #expect(queue.finish(1, availableMB: Self.plenty) == [5])
        #expect(queue.waiting.isEmpty)
    }

    @Test func lowMemoryLetsOnlyOneStartAtATime() {
        var queue = SpawnQueueState<Int>()
        #expect(queue.request(1, availableMB: 100) == true)
        #expect(queue.request(2, availableMB: 100) == false)
        #expect(queue.finish(1, availableMB: 100) == [2])
        #expect(queue.finish(2, availableMB: 100).isEmpty)
    }

    @Test func theSameTerminalIsNeverQueuedTwice() {
        var queue = SpawnQueueState<Int>()
        #expect(queue.request(1, availableMB: Self.plenty) == true)
        #expect(queue.request(1, availableMB: Self.plenty) == false)
        #expect(queue.waiting.isEmpty)
    }

    @Test func queuedCoversActiveAndWaitingTerminals() {
        var queue = SpawnQueueState<Int>()
        _ = (1...4).map { queue.request($0, availableMB: Self.plenty) }
        #expect(queue.queued == [1, 2, 3, 4])
        _ = queue.finish(4, availableMB: Self.plenty)
        #expect(queue.queued == [1, 2, 3])
    }
}
