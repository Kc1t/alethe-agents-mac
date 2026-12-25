import XCTest

@MainActor
final class ScreenCaptureTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func launch(seed: String, theme: String) -> XCUIApplication {
        launchAlethe(arguments: ["-AletheUITestSeed", seed, "-interfaceStyle", "web", "-AletheUITestTheme", theme]).0
    }

    private func capture(_ name: String, theme: String) {
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "\(theme)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func captureStartHomeAndSettings(theme: String) {
        let app = launch(seed: "screensEmpty", theme: theme)
        XCTAssertTrue(element(app, "workspace.empty").waitForExistence(timeout: 10))
        capture("01-start", theme: theme)
        app.typeKey("h", modifierFlags: [.command, .shift])
        XCTAssertTrue(element(app, "home").waitForExistence(timeout: 5))
        capture("02-home", theme: theme)
        app.typeKey("h", modifierFlags: [.command, .shift])
        app.typeKey(",", modifierFlags: .command)
        let category = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "settings.web.category.")).firstMatch
        XCTAssertTrue(category.waitForExistence(timeout: 10))
        capture("06-settings", theme: theme)
        app.terminate()
    }

    private func captureGrid(panes: Int, theme: String) {
        let app = launch(seed: "screensGrid\(panes)", theme: theme)
        XCTAssertTrue(element(app, "container.screens").waitForExistence(timeout: 10))
        capture("03-grid-\(panes)", theme: theme)
        app.terminate()
    }

    private func captureSidebarAndNewTerminal(theme: String) {
        let app = launch(seed: "sidebar", theme: theme)
        XCTAssertTrue(element(app, "sidebar.project.alpha").waitForExistence(timeout: 10))
        capture("04-sidebar", theme: theme)
        app.typeKey("t", modifierFlags: .command)
        XCTAssertTrue(element(app, "newTerminal.agent").waitForExistence(timeout: 10))
        capture("05-new-terminal", theme: theme)
        app.typeKey(.escape, modifierFlags: [])
        app.terminate()
    }

    func testCaptureMainScreens() {
        for theme in ["light", "dark"] {
            captureStartHomeAndSettings(theme: theme)
            [1, 4, 6].forEach { captureGrid(panes: $0, theme: theme) }
            captureSidebarAndNewTerminal(theme: theme)
        }
    }
}
