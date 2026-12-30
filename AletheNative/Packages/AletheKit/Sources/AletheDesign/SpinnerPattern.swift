import CoreGraphics
import Foundation

struct SpinnerPattern: Equatable, Sendable {
    struct Dot: Equatable, Sendable {
        let center: CGPoint
        let delay: Double?
        let rest: Double
    }

    struct Step: Equatable, Sendable {
        let alpha: Double
        let scale: Double
    }

    let dots: [Dot]
    let steps: [Step]
    let cycle: Double
    let dotSide: Double

    static let web = {
        let ring = [1, 2, 3, 9, 14, 19, 23, 22, 21, 15, 10, 5]
        let corners = [0, 4, 20, 24]
        let dots = (0..<25).filter { !corners.contains($0) }.map { index in
            let order = ring.firstIndex(of: index).map(Double.init)
            return Dot(center: CGPoint(x: Double(1 + index % 5 * 3) / 14, y: Double(1 + index / 5 * 3) / 14),
                       delay: order.map { 0.5 - $0 * 0.05 / 1.2 }, rest: order != nil || index == 12 ? 0.4 : 0.08)
        }
        let steps = [Step(alpha: 0.95, scale: 1.12), Step(alpha: 0.4, scale: 1), Step(alpha: 0.4, scale: 1),
                     Step(alpha: 0.08, scale: 1)]
        return SpinnerPattern(dots: dots, steps: steps, cycle: 0.5, dotSide: 2.0 / 14)
    }()

    static let native = {
        let perimeter = [(0, 0), (1, 0), (2, 0), (3, 0), (3, 1), (3, 2), (3, 3), (2, 3), (1, 3), (0, 3), (0, 2), (0, 1)]
        let dots = perimeter.enumerated().map { index, cell in
            Dot(center: CGPoint(x: Double(cell.0 * 4 + 1) / 14, y: Double(cell.1 * 4 + 1) / 14),
                delay: Double(index) * 0.15, rest: 0.12)
        }
        let steps = (0..<12).map { Step(alpha: $0 == 0 ? 1 : $0 == 1 ? 0.6 : $0 == 2 ? 0.35 : 0.12, scale: 1) }
        return SpinnerPattern(dots: dots, steps: steps, cycle: 1.8, dotSide: 2.0 / 14)
    }()

    func alpha(of dot: Dot, at time: Double) -> Double {
        guard let delay = dot.delay else { return dot.rest }
        let turn = (time - delay).truncatingRemainder(dividingBy: cycle)
        let position = (turn < 0 ? turn + cycle : turn) / cycle * Double(steps.count)
        return steps[min(steps.count - 1, Int(position))].alpha
    }
}
