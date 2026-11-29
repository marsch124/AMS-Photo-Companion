import XCTest

/// One screen test: the iPad/Mac screen in demo mode (no iPhone needed) shows its controls by their identifiers.
final class RemoteScreenTests: XCTestCase {
    func testRemoteScreenShowsItsControls() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo"]
        app.launch()
        #if os(iOS)
        if UIDevice.current.userInterfaceIdiom == .phone {
            XCTAssertTrue(app.buttons["settingsButton"].waitForExistence(timeout: 10))
            XCTAssertTrue(app.buttons["shutterButton"].exists)
            return
        }
        #endif
        XCTAssertTrue(app.buttons["shutterButton"].waitForExistence(timeout: 10))
        for id in ["proButton", "photosButton", "settingsButton", "mode-video", "lens-1", "shapeButton"] {
            XCTAssertTrue(app.buttons[id].exists, "missing \(id)")
        }
        app.buttons["shapeButton"].tap()
        XCTAssertTrue(app.buttons["shapeButton"].staticTexts["16:9"].waitForExistence(timeout: 3) || app.staticTexts["16:9"].exists)
        app.buttons["proButton"].tap()
        XCTAssertTrue(app.buttons["allAuto"].waitForExistence(timeout: 5))
    }
}
