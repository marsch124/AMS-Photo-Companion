import XCTest
@testable import PhotoCore

final class ViewerRulesTests: XCTestCase {
    func testAfterPhotoKeepsAnOldOffAndTurnsTheRestIntoStay() {
        XCTAssertEqual(AfterPhoto.stored(raw: nil, oldSwitch: nil), .stay)
        XCTAssertEqual(AfterPhoto.stored(raw: nil, oldSwitch: true), .stay)
        XCTAssertEqual(AfterPhoto.stored(raw: nil, oldSwitch: false), .off)
        XCTAssertEqual(AfterPhoto.stored(raw: "brief", oldSwitch: false), .brief)
        XCTAssertEqual(AfterPhoto.stored(raw: "nonsense", oldSwitch: nil), .stay)
    }

    func testZoomStaysBetweenWholePhotoAndTheLimit() {
        XCTAssertEqual(ViewerRules.clamp(0.2), 1)
        XCTAssertEqual(ViewerRules.clamp(3), 3)
        XCTAssertEqual(ViewerRules.clamp(99), ViewerRules.maxZoom)
        XCTAssertEqual(ViewerRules.clamp(.nan), 1)
    }

    func testFitKeepsTheShape() {
        let f = ViewerRules.fit(imageWidth: 4000, imageHeight: 3000, viewWidth: 1000, viewHeight: 1000)
        XCTAssertEqual(f.width, 1000, accuracy: 0.01)
        XCTAssertEqual(f.height, 750, accuracy: 0.01)
        XCTAssertEqual(ViewerRules.fit(imageWidth: 0, imageHeight: 0, viewWidth: 10, viewHeight: 10).width, 0)
    }

    func testDoubleTapGoesToRealSizeAndBack() {
        // 4000 dots shown on 1000 points of a 2× screen: real size is 2×.
        let real = ViewerRules.realSize(imagePixels: 4000, fittedPoints: 1000, screenScale: 2)
        XCTAssertEqual(real, 2, accuracy: 0.001)
        XCTAssertEqual(ViewerRules.realSize(imagePixels: 8000, fittedPoints: 1000, screenScale: 2), 4, accuracy: 0.001)
        // A small photo still zooms to 2×.
        XCTAssertEqual(ViewerRules.realSize(imagePixels: 600, fittedPoints: 600, screenScale: 2), 2)
        XCTAssertEqual(ViewerRules.doubleTap(from: 1, realSize: 4), 4)
        XCTAssertEqual(ViewerRules.doubleTap(from: 2.5, realSize: 4), 1)
    }

    func testThePhotoNeverLeavesTheView() {
        // Whole photo: no moving at all.
        XCTAssertEqual(ViewerRules.clampOffset(300, fitted: 1000, zoom: 1, view: 1000), 0)
        // 2×: 1000 points stick out, 500 each side.
        XCTAssertEqual(ViewerRules.clampOffset(900, fitted: 1000, zoom: 2, view: 1000), 500)
        XCTAssertEqual(ViewerRules.clampOffset(-900, fitted: 1000, zoom: 2, view: 1000), -500)
        XCTAssertEqual(ViewerRules.clampOffset(120, fitted: 1000, zoom: 2, view: 1000), 120)
        // The shorter side of a photo that is still smaller than the view does not move.
        XCTAssertEqual(ViewerRules.clampOffset(50, fitted: 400, zoom: 2, view: 1000), 0)
        XCTAssertEqual(ViewerRules.offset(100, zoomFrom: 2, to: 4), 200)
    }

    func testNeighbourStopsAtBothEnds() {
        XCTAssertNil(ViewerRules.neighbour(of: 0, by: -1, count: 3))
        XCTAssertEqual(ViewerRules.neighbour(of: 0, by: 1, count: 3), 1)
        XCTAssertNil(ViewerRules.neighbour(of: 2, by: 1, count: 3))
        XCTAssertNil(ViewerRules.neighbour(of: 0, by: 1, count: 1))
    }

    func testFlickNeedsAClearSidewaysMove() {
        XCTAssertEqual(ViewerRules.flick(dx: -120, dy: 10), 1)
        XCTAssertEqual(ViewerRules.flick(dx: 120, dy: 10), -1)
        XCTAssertEqual(ViewerRules.flick(dx: 30, dy: 0), 0)
        XCTAssertEqual(ViewerRules.flick(dx: 100, dy: 90), 0)
    }

    func testAfterBinTheNextOlderTakesItsPlace() {
        XCTAssertEqual(ViewerRules.afterBin(index: 0, count: 2), 0)   // newest binned: the next older is now first
        XCTAssertEqual(ViewerRules.afterBin(index: 2, count: 2), 1)   // oldest binned: the one before it
        XCTAssertNil(ViewerRules.afterBin(index: 0, count: 0))        // the only one: nothing left
    }

    func testAHeldKeyIsNotANewPress() {
        XCTAssertTrue(ShootRules.freshPress(sinceLast: nil))
        XCTAssertFalse(ShootRules.freshPress(sinceLast: 0.08))
        XCTAssertTrue(ShootRules.freshPress(sinceLast: 0.9))
    }

    func testZoomWords() {
        XCTAssertEqual(ViewerRules.zoomText(1), "Whole photo")
        XCTAssertEqual(ViewerRules.zoomText(2.44), "2.4×")
    }
}
