@testable import AletheDesign
import CoreGraphics
import Testing

@Suite struct MenuPlacementTests {
    private func top(_ row: CGFloat, height: CGFloat) -> CGFloat {
        MenuPlacement.submenuTop(rowTop: row, height: height, windowHeight: 800, margin: 8, inset: 5)
    }

    private func left(_ row: ClosedRange<CGFloat>, width: CGFloat) -> CGFloat {
        MenuPlacement.submenuLeft(row: row, width: width, windowWidth: 1000, margin: 8, gap: 2)
    }

    @Test func submenuOpensLevelWithItsRow() {
        #expect(top(300, height: 200) == 295)
    }

    @Test func submenuMovesUpInsteadOfRunningPastTheBottom() {
        #expect(top(700, height: 400) == 392)
        #expect(top(700, height: 784) == 8)
        #expect(top(700, height: 2000) == 8, "the first items stay reachable")
    }

    @Test func submenuOpensOnTheSideWithRoom() {
        #expect(left(100...300, width: 200) == 302)
        #expect(left(700...900, width: 200) == 498)
        #expect(left(100...900, width: 200) == 792, "with no room on either side it stays in the window")
    }
}
