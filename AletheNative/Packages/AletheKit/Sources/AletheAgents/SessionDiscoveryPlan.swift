import Foundation

public struct SessionDiscoveryPlan: Sendable {
    public static let fastDelay: Duration = .seconds(3)
    public static let fastAttempts = 10
    public static let slowDelay: Duration = .seconds(15)
    public static let slowAttempts = 8
    public static let wakeAttempts = 5
    public static let idleCheck: Duration = .seconds(1)

    private var delays: [Duration]
    private var next = 0

    public init() {
        delays = Array(repeating: Self.fastDelay, count: Self.fastAttempts)
            + Array(repeating: Self.slowDelay, count: Self.slowAttempts)
    }

    public var isExhausted: Bool { next >= delays.count }

    public var nextDelay: Duration { isExhausted ? Self.idleCheck : delays[next] }

    public mutating func advance() {
        next += 1
    }

    public mutating func wake() {
        delays = Array(repeating: Self.fastDelay, count: Self.wakeAttempts)
        next = 0
    }
}
