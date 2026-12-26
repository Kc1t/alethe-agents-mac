@testable import AletheAgents
import Foundation
import Testing

@Suite struct SessionDiscoveryPlanTests {
    @Test func aHiddenPaneScansNothingForAMinute() async {
        let run = await SimulatedDiscovery.run(for: .seconds(60), visible: false)
        #expect(run.attempts == 0)
    }

    @Test func aVisiblePaneScansTwelveTimesInTheFirstMinute() async {
        let run = await SimulatedDiscovery.run(for: .seconds(60), visible: true)
        #expect(run.attempts == 12)
    }

    @Test func discoveryGivesUpAfterEighteenScans() async {
        let run = await SimulatedDiscovery.run(for: .seconds(600), visible: true)
        #expect(run.attempts == SessionDiscoveryPlan.fastAttempts + SessionDiscoveryPlan.slowAttempts)
    }

    @Test func aSubmittedLineStartsAShortBurstAgain() async {
        let run = await SimulatedDiscovery.run(for: .seconds(600), visible: true, wakeAt: .seconds(300))
        let expected = SessionDiscoveryPlan.fastAttempts + SessionDiscoveryPlan.slowAttempts
            + SessionDiscoveryPlan.wakeAttempts
        #expect(run.attempts == expected)
    }
}

@Suite struct CodexSessionIndexTests {
    @Test func aRolloutIsReadOncePerRun() {
        let index = CodexSessionIndex()
        var reads = 0
        let read: (String) -> CodexSessionIndex.Meta? = { _ in
            reads += 1
            return CodexSessionIndex.Meta(id: "abc", cwd: "/work")
        }
        let first = index.meta(atPath: "/s/a.jsonl", read: read)
        let second = index.meta(atPath: "/s/a.jsonl", read: read)
        #expect(first == second)
        #expect(reads == 1)
    }

    @Test func anUnfinishedFirstLineIsReadAgain() {
        let index = CodexSessionIndex()
        var reads = 0
        let read: (String) -> CodexSessionIndex.Meta? = { _ in
            reads += 1
            return nil
        }
        _ = index.meta(atPath: "/s/a.jsonl", read: read)
        _ = index.meta(atPath: "/s/a.jsonl", read: read)
        #expect(reads == 2)
        #expect(index.isEmpty)
    }

    @Test func deletedRolloutsAndOldEntriesLeaveTheIndex() {
        let index = CodexSessionIndex(capacity: 2)
        let meta = CodexSessionIndex.Meta(id: "x", cwd: "/work")
        _ = index.meta(atPath: "/s/2026/01/a.jsonl") { _ in meta }
        _ = index.meta(atPath: "/s/2026/02/b.jsonl") { _ in meta }
        _ = index.meta(atPath: "/t/c.jsonl") { _ in meta }
        #expect(index.count == 2)
        index.retain(under: "/s", present: [])
        #expect(index.count == 1)
    }
}

@Suite struct SessionSnapshotThrottleTests {
    @Test func aMinuteOfTwoSecondChecksRunsTheCLIFourTimes() async {
        let throttle = SessionSnapshotThrottle(maxAge: .seconds(15))
        let start = ContinuousClock.now
        let runs = Counter()
        for second in stride(from: 0, to: 60, by: 2) {
            _ = await throttle.sessions(for: "/work", now: start + .seconds(second)) {
                await runs.increment()
                return []
            }
        }
        #expect(await runs.value == 4)
    }
}

private actor Counter {
    var value = 0
    func increment() { value += 1 }
}

private enum SimulatedDiscovery {
    struct Run {
        var attempts: Int
    }

    static func run(for span: Duration, visible: Bool, wakeAt: Duration? = nil) async -> Run {
        let clock = Box()
        let found = await Task {
            await SessionResume.discover(
                sleep: { delay in
                    clock.elapsed += delay
                    if clock.elapsed > span { withUnsafeCurrentTask { $0?.cancel() } }
                },
                isActive: { visible },
                woken: { clock.consumeWake(at: wakeAt) },
                attempt: {
                    clock.attempts += 1
                    return nil
                })
        }.value
        #expect(found == nil)
        return Run(attempts: clock.attempts)
    }
}

private final class Box: @unchecked Sendable {
    var elapsed: Duration = .zero
    var attempts = 0
    private var woke = false

    func consumeWake(at moment: Duration?) -> Bool {
        guard let moment, !woke, elapsed >= moment else { return false }
        woke = true
        return true
    }
}
