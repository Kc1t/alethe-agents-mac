public struct ChatScrollFollow: Hashable, Sendable {
    public static let stickDistance: Double = 64
    public static let awayDistance: Double = 240

    public private(set) var locked = true
    public private(set) var away = false
    private var lastTop: Double = 0
    private var holding = false

    public init() {}

    public var followsGrowth: Bool { locked && !holding }

    public mutating func scrolled(top: Double, distanceFromBottom distance: Double) {
        if distance <= Self.stickDistance {
            locked = true
        } else if top < lastTop {
            locked = false
        }
        lastTop = top
        away = distance > Self.awayDistance
    }

    public mutating func wheel(deltaY: Double) {
        if deltaY < 0 { locked = false }
    }

    public mutating func hold() {
        holding = true
    }

    public mutating func release() {
        holding = false
    }

    public mutating func pinned(top: Double) {
        lastTop = top
        away = false
    }

    public mutating func jump() {
        locked = true
        away = false
    }
}
