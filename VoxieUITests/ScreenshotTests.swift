import XCTest

/// Walks the main screens in dark and light and keeps a screenshot of each.
/// CI exports the attachments from the .xcresult so they can be checked from Linux.
final class ScreenshotTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    func testDarkScreens() { capture(appearance: "dark") }
    func testLightScreens() { capture(appearance: "light") }

    private func capture(appearance: String) {
        let app = XCUIApplication()
        app.launchArguments += ["-uiAppearance", appearance]
        app.launch()

        snap(app, "\(appearance)-01-home")

        // The hero's Listen opens the player (a sample book: nothing to play).
        let listen = app.buttons["listen"]
        if listen.waitForExistence(timeout: 5) {
            listen.tap()
            let close = app.buttons["player-close"]
            if close.waitForExistence(timeout: 5) {
                XCTAssertTrue(app.staticTexts["player-message"].exists, "The sample player says why nothing plays")
                XCTAssertTrue(app.descendants(matching: .any)["transcript"].firstMatch.waitForExistence(timeout: 5),
                              "The sample book's text")
                snap(app, "\(appearance)-01e-player")
                app.buttons["transcript-toggle"].tap()
                sleep(1)
                snap(app, "\(appearance)-01g-player-cover")
                app.buttons["transcript-toggle"].tap()
                close.tap()
                sleep(1)
                XCTAssertTrue(app.descendants(matching: .any)["mini-player"].firstMatch.waitForExistence(timeout: 5),
                              "Mini player above the tabs")
                snap(app, "\(appearance)-01f-mini-player")
            } else {
                XCTFail("Player did not open")
            }
        } else {
            XCTFail("Listen button not found on the sample Home")
        }
        app.swipeUp()
        snap(app, "\(appearance)-01b-home-scrolled")

        // Signed out: the sample page offers to connect to the server.
        let connect = app.buttons["connect"]
        if connect.waitForExistence(timeout: 5) {
            connect.tap()
            snap(app, "\(appearance)-01c-sign-in")
            app.buttons["Cancel"].tap()
            // Past the hero: a blurred strip should sit behind the clock.
            // Wait for the sheet to finish closing, or the swipe is lost.
            sleep(2)
            app.swipeUp()
            snap(app, "\(appearance)-01d-home-past-hero")
        } else {
            XCTFail("Connect button not found on the sample Home")
        }
        for (index, tab) in ["Library", "Radar", "Search"].enumerated() {
            let button = app.tabBars.buttons[tab].firstMatch
            if button.waitForExistence(timeout: 5) {
                button.tap()
            } else {
                XCTFail("Tab \(tab) not found")
            }
            snap(app, "\(appearance)-0\(index + 2)-\(tab.lowercased())")
        }
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
