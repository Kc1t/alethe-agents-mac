import CoreGraphics
import Foundation

public struct HomeSquares: Sendable {
    public struct Position: Hashable, Sendable {
        public let x: Int
        public let y: Int

        public init(x: Int, y: Int) {
            self.x = x
            self.y = y
        }
    }

    public enum Light: Sendable {
        case hot, near
    }

    public struct Square: Identifiable, Equatable, Sendable {
        public let position: Position
        public let logo: String
        public internal(set) var isOn = false
        public internal(set) var showsLogo = false
        public internal(set) var isBehind = false
        public internal(set) var light: Light?
        var since: TimeInterval = 0

        public var id: Position { position }
    }

    public struct Stage: Equatable, Sendable {
        public var size: CGSize
        public var floor: CGFloat
        public var content: CGRect

        public init(size: CGSize, floor: CGFloat, content: CGRect) {
            self.size = size
            self.floor = floor
            self.content = content
        }
    }

    public static let logos = [
        "claude", "codex", "cursor", "copilot", "opencode", "antigravity",
        "kimi", "kiro", "grok", "codewhale", "freebuff",
    ]
    public static let columns = 26
    public static let rows = 9
    public static let side: CGFloat = 72
    public static let pitch: CGFloat = 80
    public static let logoSide: CGFloat = 30
    public static let top: CGFloat = 10
    public static let resumeDelay: TimeInterval = 0.7

    static let edge: CGFloat = 12
    static let litShare = 0.36
    static let logoShare = 0.7
    static let minimumLit: TimeInterval = 2.6
    static let seedAge: TimeInterval = 20

    public private(set) var squares: [Square]
    private(set) var room: [Int] = []
    private var lit: [Int] = []

    public init() {
        let first = -Self.columns / 2
        let count = Self.logos.count
        squares = (0..<Self.columns).flatMap { column in
            (0..<Self.rows).map { row in
                let position = Position(x: first + column, y: row)
                let logo = ((2 * position.x + 5 * position.y) % count + count) % count
                return Square(position: position, logo: Self.logos[logo])
            }
        }
    }

    public static func beatDelay() -> TimeInterval { 0.32 + .random(in: 0..<0.32) }

    public static func origin(of position: Position, width: CGFloat) -> CGPoint {
        CGPoint(x: width / 2 + CGFloat(position.x) * pitch, y: top + CGFloat(position.y) * pitch)
    }

    public static func fade(at originY: CGFloat, height: CGFloat) -> Double {
        guard height > 0 else { return 1 }
        return min(1, max(0, (1 - (originY + side / 2) / height) / 0.3))
    }

    var target: Int { Int((Double(room.count) * Self.litShare).rounded()) }

    public mutating func arrange(_ stage: Stage, now: TimeInterval) {
        let floor = min(stage.size.height, stage.floor)
        let content = stage.content.insetBy(dx: -Self.edge, dy: -Self.edge)
        room = []
        for index in squares.indices {
            let frame = CGRect(origin: Self.origin(of: squares[index].position, width: stage.size.width),
                               size: CGSize(width: Self.side, height: Self.side))
            let beside = stage.content.isEmpty || frame.maxX < content.minX || frame.minX > content.maxX
            squares[index].isBehind = !beside && frame.maxY > content.minY && frame.minY < content.maxY
            let visible = frame.minX >= Self.edge && frame.maxX <= stage.size.width - Self.edge
                && frame.maxY <= floor - Self.edge
            if visible && beside {
                room.append(index)
            } else if squares[index].isOn {
                turnOff(index)
            }
        }
        while room.filter({ squares[$0].isOn }).count < target, let index = freeSquare() {
            turnOn(index, since: now - .random(in: 0..<Self.seedAge))
        }
    }

    public mutating func beat(now: TimeInterval) {
        let on = room.filter { squares[$0].isOn }
        if on.count >= target {
            let oldest = on.filter { now - squares[$0].since > Self.minimumLit }
                .min { squares[$0].since < squares[$1].since }
            if let oldest { turnOff(oldest) }
        }
        if on.count <= target, let index = freeSquare() { turnOn(index, since: now) }
    }

    public static func position(at point: CGPoint, width: CGFloat) -> Position {
        Position(x: Int(((point.x - width / 2) / pitch).rounded(.down)),
                 y: Int(((point.y - top) / pitch).rounded(.down)))
    }

    public func isLit(_ position: Position?) -> Bool {
        lit.first.map { squares[$0].position } == position.flatMap(index).map { squares[$0].position }
    }

    public mutating func light(_ position: Position?) {
        guard !isLit(position) else { return }
        for index in lit { squares[index].light = nil }
        lit = position.flatMap(index).map { [$0] + neighbours(of: $0) } ?? []
        for (order, index) in lit.enumerated() { squares[index].light = order == 0 ? .hot : .near }
    }

    private func index(_ position: Position) -> Int? {
        let column = position.x + Self.columns / 2
        guard (0..<Self.columns).contains(column), (0..<Self.rows).contains(position.y) else { return nil }
        return column * Self.rows + position.y
    }

    private func neighbours(of index: Int) -> [Int] {
        let center = squares[index].position
        return [(1, 0), (-1, 0), (0, 1), (0, -1)].compactMap { step in
            self.index(Position(x: center.x + step.0, y: center.y + step.1))
        }
    }

    private func freeSquare() -> Int? {
        room.filter { index in
            !squares[index].isOn && neighbours(of: index).filter { squares[$0].isOn }.count < 2
        }.randomElement()
    }

    private mutating func turnOff(_ index: Int) {
        squares[index].isOn = false
        squares[index].showsLogo = false
    }

    private mutating func turnOn(_ index: Int, since: TimeInterval) {
        let square = squares[index]
        let repeated = room.contains { other in
            other != index && squares[other].logo == square.logo
                && (squares[other].position.x < 0) == (square.position.x < 0)
                && (squares[other].showsLogo || squares[other].light == .hot)
        }
        squares[index].since = since
        squares[index].showsLogo = !repeated && Double.random(in: 0..<1) < Self.logoShare
        squares[index].isOn = true
    }
}
