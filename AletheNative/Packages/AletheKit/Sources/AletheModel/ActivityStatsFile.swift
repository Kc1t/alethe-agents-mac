import Foundation

extension ActivityStats {
    public static let retainedDays = 400

    public mutating func pruneOldDays() {
        guard let newest = days.keys.max(), let date = Self.date(of: newest),
              let oldest = Self.utc.date(byAdding: .day, value: -Self.retainedDays, to: date) else { return }
        let kept = Self.day(oldest, calendar: Self.utc)
        days = days.filter { $0.key >= kept }
    }

    static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    static func date(of day: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard day.count == 10, parts.count == 3 else { return nil }
        let components = DateComponents(year: parts[0], month: parts[1], day: parts[2])
        guard let date = utc.date(from: components), Self.day(date, calendar: utc) == day else { return nil }
        return date
    }
}

public struct ActivityStatsFile: Sendable {
    private struct Stamp: Equatable, Sendable {
        let size: Int?
        let modified: Date?
    }

    public let url: URL
    public private(set) var reads = 0
    private var cached: ActivityStats?
    private var stamp: Stamp?

    public init(url: URL) {
        self.url = url
    }

    public mutating func current() -> ActivityStats {
        (try? loaded()) ?? ActivityStats()
    }

    @discardableResult
    public mutating func append(_ samples: [ActivitySample]) -> Bool {
        guard !samples.isEmpty else { return true }
        guard var stats = try? loaded() else { return false }
        stats.record(samples)
        stats.pruneOldDays()
        guard (try? stats.save(to: url)) != nil else { return false }
        cached = stats
        stamp = Self.stamp(of: url)
        return true
    }

    public mutating func clear() {
        try? FileManager.default.removeItem(at: url)
        cached = nil
        stamp = nil
    }

    private mutating func loaded() throws -> ActivityStats {
        let now = Self.stamp(of: url)
        if let cached, now == stamp { return cached }
        reads += 1
        let stats = try ActivityStats.load(from: url)
        cached = stats
        stamp = now
        return stats
    }

    private static func stamp(of url: URL) -> Stamp {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attributes?[.size] as? NSNumber)?.intValue
        return Stamp(size: size, modified: attributes?[.modificationDate] as? Date)
    }
}
