import CoreGraphics
import Testing

@testable import AletheModel

struct StartupWaveTests {
    private let squares = StartupWave.squares(covering: CGSize(width: 1440, height: 860))

    @Test(arguments: [500, 800, 860, 1080, 1440, 2560] as [CGFloat])
    func reachesBothEdgesOfTheWindow(length: CGFloat) {
        let covered = CGFloat(StartupWave.squaresAside(length)) * 2 * HomeSquares.pitch + HomeSquares.side
        #expect(covered >= length)
        #expect(covered - 2 * HomeSquares.pitch < length)
    }

    @Test func putsALogoInAboutOneSquareOutOfSix() {
        #expect(squares.count == 19 * 11)
        #expect(squares.filter { $0.logo != nil }.count == 33)
    }

    @Test func startsInTheMiddleAndGetsLaterAndWeakerOutwards() {
        let middle = squares.count / 2
        let outwards = squares[middle..<middle + 10]
        #expect(outwards.first?.position == HomeSquares.Position(x: 0, y: 0))
        #expect(outwards.first?.delay == 0)
        #expect(outwards.first?.strength == 1)
        for (near, far) in zip(outwards, outwards.dropFirst()) {
            #expect(far.delay > near.delay)
            #expect(far.strength < near.strength)
        }
    }

    @Test func neverLetsASquareVanish() {
        let wide = StartupWave.squares(covering: CGSize(width: 3440, height: 1440))
        #expect(wide.map(\.strength).min() == StartupWave.minimumStrength)
    }

    @Test func keepsLogosApartWhereverTheMapRepeats() {
        for x in -30...30 {
            for y in -20...20 {
                guard let logo = StartupWave.logo(at: .init(x: x, y: y)) else { continue }
                for dx in -2...2 {
                    for dy in -2...2 where (dx, dy) != (0, 0) {
                        let other = StartupWave.logo(at: .init(x: x + dx, y: y + dy))
                        #expect(other != logo)
                        if max(abs(dx), abs(dy)) == 1 { #expect(other == nil) }
                    }
                }
            }
        }
    }
}
