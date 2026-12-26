@testable import AletheModel
import Foundation
import Testing

@Suite struct UIRestoreTests {
    private func data(_ json: String) -> Data { Data(json.utf8) }

    @Test func reopensOnTheScreenAndRightTabItWasLeftOn() {
        let saved = UIRestore.read(data(#"{"view":"home","rightSidebarMode":"mcp","leftSidebarTab":"files"}"#))
        #expect(saved == SavedUI(view: "home", rightSidebarMode: "mcp", leftSidebarTab: "files"))
        #expect(UIRestore.startsOnHome(alwaysStartOnHome: false, saved: saved))
    }

    @Test func startsOnHomeWhenAskedAndOnTheWorkspaceByDefault() {
        #expect(UIRestore.startsOnHome(alwaysStartOnHome: true, saved: SavedUI(view: "workspace")))
        #expect(!UIRestore.startsOnHome(alwaysStartOnHome: false, saved: UIRestore.read(nil)))
    }

    @Test func dropsUnknownViewsAndTabsThatDoNotLast() {
        let saved = UIRestore.read(data(#"{"view":"nowhere","rightSidebarMode":"docs","leftSidebarTab":""}"#))
        #expect(saved == SavedUI())
        #expect(UIRestore.read(data("not json")) == SavedUI())
    }

    @Test func savingKeepsTheLastLastingRightTab() {
        let previous = SavedUI(view: "home", rightSidebarMode: "prs", leftSidebarTab: "projects")
        let next = UIRestore.saving(showingHome: false, rightSidebarMode: "docs", leftSidebarTab: nil,
                                    previous: previous)
        #expect(next == SavedUI(view: "workspace", rightSidebarMode: "prs", leftSidebarTab: "projects"))
        let encoded = try? JSONEncoder().encode(next)
        #expect(UIRestore.read(encoded) == next)
    }
}
