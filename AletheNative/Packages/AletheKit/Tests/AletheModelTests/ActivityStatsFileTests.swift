@testable import AletheModel
import Foundation
import Testing

struct ActivityStatsFileTests {
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "activity-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func sample(_ date: String, _ duration: UInt64 = 5_000) -> ActivitySample {
        ActivitySample(date: date, durationMS: duration, appFocused: true, userActive: true)
    }

    @Test func daysMoreThanTheLimitBeforeTheNewestAreDropped() {
        var stats = ActivityStats()
        for day in ["2025-01-01", "2025-11-17", "2025-11-18", "2026-12-23"] { stats.days[day] = ActivityTotals() }
        stats.pruneOldDays()
        #expect(stats.days.keys.sorted() == ["2025-11-18", "2026-12-23"])
    }

    @Test func anUnreadableNewestDayPrunesNothing() {
        var stats = ActivityStats()
        for day in ["2020-01-01", "9999-99-99"] { stats.days[day] = ActivityTotals() }
        stats.pruneOldDays()
        #expect(stats.days.count == 2)
    }

    @Test func appendsReadTheFileOnceAndKeepOnlyTheRetainedDays() throws {
        let url = try folder().appending(path: "activity.json")
        var file = ActivityStatsFile(url: url)
        #expect(file.append([sample("2025-01-01")]) == true)
        #expect(file.append([sample("2026-12-23")]) == true)
        #expect(file.append([sample("2026-12-23")]) == true)
        #expect(file.current().days["2026-12-23"]?.totals.appOpenMs == 10_000)
        #expect(file.reads == 1)
        #expect(try ActivityStats.load(from: url).days.keys.sorted() == ["2026-12-23"])
    }

    @Test func aFileReplacedFromOutsideIsReadAgain() throws {
        let url = try folder().appending(path: "activity.json")
        var file = ActivityStatsFile(url: url)
        #expect(file.append([sample("2026-12-20")]) == true)
        var other = ActivityStats()
        other.record([sample("2026-12-21", 7_000), sample("2026-12-21", 7_000)])
        try other.save(to: url)
        #expect(file.append([sample("2026-12-22")]) == true)
        let stats = file.current()
        #expect(stats.days["2026-12-20"] == nil)
        #expect(stats.days["2026-12-21"]?.totals.appOpenMs == 14_000)
        #expect(stats.days["2026-12-22"]?.totals.appOpenMs == 5_000)
        #expect(file.reads == 2)
    }

    @Test func aFailedWriteKeepsNothingSoTheSamplesCanBeSentAgain() throws {
        let root = try folder()
        let blocker = root.appending(path: "blocker")
        try Data().write(to: blocker)
        var file = ActivityStatsFile(url: blocker.appending(path: "activity.json"))
        #expect(file.append([sample("2026-12-22")]) == false)
        #expect(file.current().days.isEmpty)
    }
}
