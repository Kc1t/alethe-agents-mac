import CoreGraphics
import Foundation

public enum StartupWave {
    public struct Square: Equatable, Sendable {
        public let position: HomeSquares.Position
        public let logo: String?
        public let delay: TimeInterval
        public let strength: Double
    }

    public static let cycle: TimeInterval = 2

    static let step: TimeInterval = 0.075
    static let falloff = 0.068
    static let minimumStrength = 0.34

    static let logoMap: [[Character]] = [
        "1.a.6.9...7.5..0..",
        "........3.........",
        "....0.4....6.2.1..",
        ".2................",
        ".......5.a.1..8.7.",
        "9.5..8............",
        ".......2.0..9.4...",
        ".3..............a.",
        "...5..1..3.6.7....",
        "..................",
    ].map(Array.init)
    static let logoMapMiddle = HomeSquares.Position(x: 8, y: 4)

    public static func squares(covering size: CGSize) -> [Square] {
        let columns = squaresAside(size.width)
        let rows = squaresAside(size.height)
        return (-rows...rows).flatMap { row in
            (-columns...columns).map { column in
                let position = HomeSquares.Position(x: column, y: row)
                let distance = hypot(Double(column), Double(row))
                return Square(position: position, logo: logo(at: position), delay: distance * step,
                              strength: max(minimumStrength, 1 - distance * falloff))
            }
        }
    }

    static func squaresAside(_ length: CGFloat) -> Int {
        max(0, Int(((length - HomeSquares.side) / 2 / HomeSquares.pitch).rounded(.up)))
    }

    static func logo(at position: HomeSquares.Position) -> String? {
        let row = logoMap[wrap(position.y + logoMapMiddle.y, logoMap.count)]
        return row[wrap(position.x + logoMapMiddle.x, row.count)].hexDigitValue.map { HomeSquares.logos[$0] }
    }

    private static func wrap(_ value: Int, _ length: Int) -> Int { (value % length + length) % length }
}
