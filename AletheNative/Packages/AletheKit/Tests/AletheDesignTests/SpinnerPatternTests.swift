@testable import AletheDesign
import Foundation
import Testing

@Suite("The working spinner")
struct SpinnerPatternTests {
    private static let ring = [1, 2, 3, 9, 14, 19, 23, 22, 21, 15, 10, 5]

    private static func drawnBefore(order: Int, at time: Double) -> Double {
        let phase = (time + Double(order) * 0.05 / 1.2).truncatingRemainder(dividingBy: 1.5) / 1.5
        let step = Int(phase * 12) % 4
        return step == 0 ? 0.95 : step == 3 ? 0.08 : 0.4
    }

    @Test("lights the same dots at the same moment as the old drawing")
    func matchesTheOldDrawing() throws {
        let pattern = SpinnerPattern.web
        #expect(pattern.dots.count == 21)
        for (order, index) in Self.ring.enumerated() {
            let center = CGPoint(x: Double(1 + index % 5 * 3) / 14, y: Double(1 + index / 5 * 3) / 14)
            let dot = try #require(pattern.dots.first { $0.center == center })
            for tick in 0..<90 {
                let time = 100 + Double(tick) / 60 + 0.0031
                #expect(pattern.alpha(of: dot, at: time) == Self.drawnBefore(order: order, at: time))
            }
        }
    }

    @Test("keeps the centre still and the inner dots faint")
    func restsInside() {
        let still = SpinnerPattern.web.dots.filter { $0.delay == nil }
        #expect(still.count == 9)
        #expect(still.filter { $0.rest == 0.4 }.count == 1)
    }

    @Test("walks one dot at a time around the native ring")
    func walksTheNativeRing() {
        let pattern = SpinnerPattern.native
        for step in 0..<24 {
            let time = (Double(step) + 0.5) * 0.15
            let bright = pattern.dots.indices.filter { pattern.alpha(of: pattern.dots[$0], at: time) == 1 }
            #expect(bright == [step % 12])
        }
    }
}
