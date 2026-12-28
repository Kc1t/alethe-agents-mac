import CoreGraphics
import Testing

@testable import AletheModel

struct HomeSquaresTests {
    private let stage = HomeSquares.Stage(size: CGSize(width: 1400, height: 700), floor: 560,
                                          content: CGRect(x: 390, y: 120, width: 620, height: 320))

    private func logos() -> [HomeSquares.Position: String] {
        Dictionary(uniqueKeysWithValues: HomeSquares().squares.map { ($0.position, $0.logo) })
    }

    @Test func fillsAGridCentredOnTheMiddleColumn() {
        let columns = HomeSquares().squares.map(\.position.x)
        #expect(columns.count == HomeSquares.columns * HomeSquares.rows)
        #expect(columns.min() == -HomeSquares.columns / 2)
        #expect(columns.max() == HomeSquares.columns / 2 - 1)
    }

    @Test func neverPutsALogoNextToItself() {
        let logos = logos()
        for (position, logo) in logos {
            for step in [(1, 0), (0, 1), (1, 1), (1, -1)] {
                #expect(logos[.init(x: position.x + step.0, y: position.y + step.1)] != logo)
            }
        }
        #expect(Set(logos.values) == Set(HomeSquares.logos))
    }

    @Test func lightsOnlySquaresBesideTheContent() {
        var squares = HomeSquares()
        squares.arrange(stage, now: 100)
        let on = squares.squares.filter(\.isOn)
        #expect(!on.isEmpty)
        #expect(on.count <= squares.target)
        for square in on {
            let origin = HomeSquares.origin(of: square.position, width: stage.size.width)
            #expect(origin.x + HomeSquares.side < stage.content.minX || origin.x > stage.content.maxX)
            #expect(origin.x >= 0 && origin.x + HomeSquares.side <= stage.size.width)
            #expect(origin.y + HomeSquares.side <= stage.floor)
            #expect(!square.isBehind)
        }
    }

    @Test func turnsOffSquaresThatNoLongerFit() {
        var squares = HomeSquares()
        squares.arrange(stage, now: 100)
        squares.arrange(.init(size: CGSize(width: 640, height: 700), floor: 560,
                              content: CGRect(x: 10, y: 120, width: 620, height: 320)), now: 101)
        #expect(squares.squares.allSatisfy { !$0.isOn })
    }

    @Test func aBeatSwapsSquaresAndKeepsTheAmount() {
        var squares = HomeSquares()
        squares.arrange(stage, now: 100)
        let before = squares.squares.filter(\.isOn).map(\.position)
        for step in 1...40 { squares.beat(now: 100 + Double(step)) }
        let after = squares.squares.filter(\.isOn).map(\.position)
        #expect(before != after)
        #expect(!after.isEmpty)
        #expect(after.count <= squares.target + 1)
    }

    @Test func fadesOutTowardsTheBottom() {
        #expect(HomeSquares.fade(at: 10, height: 700) == 1)
        #expect((0.01..<0.99).contains(HomeSquares.fade(at: 570, height: 700)))
        #expect(HomeSquares.fade(at: 690, height: 700) == 0)
    }

    @Test func thePointerLightsASquareAndItsNeighbours() {
        var squares = HomeSquares()
        let position = HomeSquares.position(at: CGPoint(x: 705, y: 95), width: 1400)
        #expect(position == .init(x: 0, y: 1))
        squares.light(position)
        #expect(squares.squares.filter { $0.light == .hot }.map(\.position) == [position])
        #expect(squares.squares.filter { $0.light == .near }.count == 4)
        #expect(squares.isLit(position))
        squares.light(.init(x: 99, y: 0))
        #expect(squares.squares.allSatisfy { $0.light == nil })
    }
}
