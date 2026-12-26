import Foundation

public struct TerminalOutputRate: Hashable, Sendable {
    public let tab: TabID
    public let bytesPerSecond: Double

    public init(tab: TabID, bytesPerSecond: Double) {
        self.tab = tab
        self.bytesPerSecond = bytesPerSecond
    }
}

public struct UIStall: Hashable, Sendable {
    public let at: TimeInterval
    public let duration: TimeInterval
    public let flooding: TerminalOutputRate?
}

public struct UIStallMonitor: Sendable {
    public static let tick: TimeInterval = 0.2
    public static let minimum: TimeInterval = 0.4
    public static let maximum: TimeInterval = 60
    public static let shownFor: TimeInterval = 15
    public static let floodBytesPerSecond: Double = 200_000

    public private(set) var last: UIStall?
    private var lastTickAt: TimeInterval
    private var wasHidden = false

    public init(startedAt now: TimeInterval) {
        lastTickAt = now
    }

    @discardableResult
    public mutating func tick(at now: TimeInterval, hidden: Bool,
                              busiest: () -> TerminalOutputRate?) -> UIStall? {
        let late = now - lastTickAt - Self.tick
        lastTickAt = now
        let comingBack = wasHidden
        wasHidden = hidden
        guard !hidden, !comingBack, late >= Self.minimum, late <= Self.maximum else { return nil }
        let flooding = busiest().flatMap { $0.bytesPerSecond >= Self.floodBytesPerSecond ? $0 : nil }
        let stall = UIStall(at: now, duration: (late * 1000).rounded() / 1000, flooding: flooding)
        last = stall
        return stall
    }

    public func current(at now: TimeInterval) -> UIStall? {
        guard let last, now - last.at <= Self.shownFor else { return nil }
        return last
    }
}

public struct TerminalOutputMeter: Sendable {
    public static let window: TimeInterval = 1

    private struct Sample: Sendable {
        let at: TimeInterval
        let tab: TabID
        let bytes: Int
    }

    private var samples: [Sample] = []
    private var first = 0

    public init() {}

    public mutating func record(_ bytes: Int, from tab: TabID, at now: TimeInterval) {
        samples.append(Sample(at: now, tab: tab, bytes: bytes))
        trim(before: now - Self.window)
    }

    public mutating func busiest(at now: TimeInterval) -> TerminalOutputRate? {
        trim(before: now - Self.window)
        let totals = samples[first...].reduce(into: [TabID: Int]()) { $0[$1.tab, default: 0] += $1.bytes }
        guard let top = totals.max(by: { $0.value < $1.value }) else { return nil }
        return TerminalOutputRate(tab: top.key, bytesPerSecond: Double(top.value) / Self.window)
    }

    private mutating func trim(before cutoff: TimeInterval) {
        while first < samples.count, samples[first].at < cutoff { first += 1 }
        guard first > 256, first * 2 > samples.count else { return }
        samples.removeFirst(first)
        first = 0
    }
}
