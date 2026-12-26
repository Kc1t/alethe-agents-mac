import XCTest

@MainActor
final class MarkdownPaneTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func startEditing(_ app: XCUIApplication) {
        element(app, "markdown.more").click()
        XCTAssertTrue(element(app, "markdown.edit").waitForExistence(timeout: 5), "the ⋯ menu offers Edit")
        element(app, "markdown.edit").click()
    }

    private func close(_ app: XCUIApplication) {
        element(app, "pane.close").click()
        let sheet = app.sheets.buttons["Close"].firstMatch
        let confirm = sheet.waitForExistence(timeout: 2) ? sheet : app.dialogs.buttons["Close"].firstMatch
        confirm.click()
    }

    func testRendersEditsSavesAndCloses() {
        let (app, _) = launchAlethe(arguments: ["-AletheUITestSeed", "markdown"])
        XCTAssertTrue(element(app, "markdown.rendered").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Seeded"].waitForExistence(timeout: 5), "the heading is rendered")

        startEditing(app)
        let editor = app.textViews["markdown.editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.click()
        editor.typeKey("a", modifierFlags: .command)
        editor.typeText("# Updated\n")
        element(app, "markdown.save").click()
        XCTAssertTrue(app.staticTexts["Updated"].waitForExistence(timeout: 5), "saved text is rendered")

        close(app)
        XCTAssertTrue(eventually { !self.element(app, "markdown.pane").exists })
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(element(app, "markdown.pane").waitForExistence(timeout: 5), "closing is undoable")
        app.terminate()
    }

    func testHeaderButtonsReceiveClicksAtThreeZoomLevels() {
        for (label, keys) in [("90 %", ["-"]), ("100 %", []), ("120 %", ["+", "+"])] {
            let (app, _) = launchAlethe(arguments: ["-AletheUITestSeed", "markdown"])
            XCTAssertTrue(element(app, "markdown.rendered").waitForExistence(timeout: 5))
            for key in keys { app.typeKey(key, modifierFlags: .command) }
            startEditing(app)
            XCTAssertTrue(app.textViews["markdown.editor"].waitForExistence(timeout: 5), "edit missed at \(label)")
            element(app, "markdown.cancelEdit").click()
            XCTAssertTrue(element(app, "markdown.rendered").waitForExistence(timeout: 5), "cancel missed at \(label)")
            close(app)
            XCTAssertTrue(eventually { !self.element(app, "markdown.pane").exists }, "close missed at \(label)")
            app.terminate()
        }
    }
}
