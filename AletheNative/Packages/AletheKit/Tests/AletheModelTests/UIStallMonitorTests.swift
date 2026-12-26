@testable import AletheModel
import Foundation
import Testing

@Suite struct UIStallMonitorTests {
    private static let codex = TabID(rawValue: "codex")

    @Test func reportsNothingWhileTheTimerFiresOnTime() {
        var monitor = UIStallMonitor(startedAt: 1)
        var clock: TimeInterval = 1
        for _ in 0..<10 {
            clock += UIStallMonitor.tick + 0.02
            monitor.tick(at: clock, hidden: false, busiest: { nil })
        }
        #expect(monitor.current(at: clock) == nil)
    }

    @Test func reportsALateTimerAndNamesAFloodingTerminal() {
        var monitor = UIStallMonitor(startedAt: 1)
        let busy = TerminalOutputRate(tab: Self.codex, bytesPerSecond: UIStallMonitor.floodBytesPerSecond * 2)
        let now = 1 + UIStallMonitor.tick + 1.2
        let stall = monitor.tick(at: now, hidden: false, busiest: { busy })
        #expect(stall?.duration == 1.2)
        #expect(stall?.flooding?.tab == Self.codex)
        #expect(monitor.current(at: now) == stall)
    }

    @Test func blamesNoTerminalWhenNoneWasPrintingMuch() {
        var monitor = UIStallMonitor(startedAt: 1)
        let quiet = TerminalOutputRate(tab: Self.codex, bytesPerSecond: 500)
        let now = 1 + UIStallMonitor.tick + UIStallMonitor.minimum + 0.1
        let stall = monitor.tick(at: now, hidden: false, busiest: { quiet })
        #expect(stall != nil)
        #expect(stall?.flooding == nil)
    }

    @Test func ignoresAHiddenWindowIncludingTheFirstTickBack() {
        var monitor = UIStallMonitor(startedAt: 1)
        #expect(monitor.tick(at: 6, hidden: true, busiest: { nil }) == nil)
        #expect(monitor.tick(at: 11, hidden: false, busiest: { nil }) == nil)
        #expect(monitor.current(at: 11) == nil)
    }

    @Test func ignoresAGapLongerThanAMinuteAsSleep() {
        var monitor = UIStallMonitor(startedAt: 1)
        #expect(monitor.tick(at: 1 + UIStallMonitor.maximum + 5, hidden: false, busiest: { nil }) == nil)
    }

    @Test func stopsReportingTheStallOnceItIsOld() {
        var monitor = UIStallMonitor(startedAt: 1)
        let now = 1 + UIStallMonitor.tick + 2
        monitor.tick(at: now, hidden: false, busiest: { nil })
        #expect(monitor.current(at: now + UIStallMonitor.shownFor + 0.01) == nil)
    }

    @Test func theMeterFindsTheTerminalPrintingTheMostInTheLastSecond() {
        var meter = TerminalOutputMeter()
        let shell = TabID(rawValue: "shell")
        meter.record(900_000, from: shell, at: 0)
        meter.record(300_000, from: Self.codex, at: 0.9)
        meter.record(100_000, from: shell, at: 1.6)
        #expect(meter.busiest(at: 1.7) == TerminalOutputRate(tab: Self.codex, bytesPerSecond: 300_000))
        #expect(meter.busiest(at: 3) == nil)
    }

    @Test func theMeterKeepsCountingAfterDroppingManyOldSamples() {
        var meter = TerminalOutputMeter()
        for step in 0..<2000 { meter.record(10, from: Self.codex, at: Double(step) * 0.01) }
        #expect(meter.busiest(at: 19.995) == TerminalOutputRate(tab: Self.codex, bytesPerSecond: 1000))
    }

    @Test func readsTheBusiestTerminalOnlyForAStall() {
        var monitor = UIStallMonitor(startedAt: 1)
        var asked = 0
        monitor.tick(at: 1 + UIStallMonitor.tick, hidden: false) {
            asked += 1
            return nil
        }
        #expect(asked == 0)
    }
}
