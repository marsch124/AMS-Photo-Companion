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

    /// 0.7: the photo that stays open over the live picture — Close, the arrow to the older photo, zoom.
    func testOpenPhotoHasCloseArrowsAndZoom() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demoShowPhoto"]
        app.launch()
        #if os(iOS)
        if UIDevice.current.userInterfaceIdiom == .phone { throw XCTSkip("the iPhone is the camera") }
        #endif
        XCTAssertTrue(app.buttons["viewerClose"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["1 of 3"].exists)
        XCTAssertFalse(app.buttons["viewerNewer"].exists)
        XCTAssertTrue(app.staticTexts["Whole photo"].waitForExistence(timeout: 5))
        app.buttons["viewerZoomIn"].tap()
        XCTAssertTrue(app.staticTexts["1.5×"].waitForExistence(timeout: 3))
        app.buttons["viewerOlder"].tap()
        XCTAssertTrue(app.staticTexts["2 of 3"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["1.5×"].exists, "the zoom is kept from photo to photo")
        XCTAssertTrue(app.buttons["viewerNewer"].exists)
        // 0.9: sharpness marks on and off, and Bin: the next photo takes the binned one's place.
        let sharp = app.buttons["viewerSharp"]
        XCTAssertTrue(sharp.exists)
        let before = sharp.value as? String
        sharp.tap()
        XCTAssertNotEqual(sharp.value as? String, before)
        app.buttons["viewerBin"].tap()
        XCTAssertTrue(app.staticTexts["2 of 2"].waitForExistence(timeout: 3))
        app.buttons["viewerClose"].tap()
        XCTAssertTrue(app.buttons["viewerClose"].waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.buttons["shutterButton"].exists)
    }
}
