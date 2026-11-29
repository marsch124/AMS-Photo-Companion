import XCTest
@testable import PhotoCore

final class SeriesTests: XCTestCase {
    func testStackPositionsStayInsideAndSpread() {
        let p = SeriesRules.stackPositions(center: 0.05)
        XCTAssertEqual(p.count, 5)
        XCTAssertEqual(p.first!, 0, accuracy: 0.001)
        XCTAssertEqual(p.last!, 0.32, accuracy: 0.001)
        XCTAssertEqual(SeriesRules.stackPositions(center: 0.99).last!, 1, accuracy: 0.001)
    }

    func testNightKeepsBrightness() {
        let (t, iso) = SeriesRules.nightExposure(seconds: 1.0 / 30, iso: 1600, longest: 1, isoRange: 32...3200)
        XCTAssertEqual(t, 0.25)
        XCTAssertEqual(Double(iso), 1600 * (1.0 / 30) / 0.25, accuracy: 0.5)
    }

    func testCheeseAsLastWordOnly() {
        XCTAssertTrue(CheeseRules.heard("Say cheese"))
        XCTAssertTrue(CheeseRules.heard("CHEESE!"))
        XCTAssertFalse(CheeseRules.heard("cheesecake"))
        XCTAssertFalse(CheeseRules.heard("cheese please"))
    }

    func testRaisedOpenHand() {
        typealias P = HandRules.Point
        let wrist = P(0.5, 0.3)
        let open = (0..<4).map { i in (knuckle: P(0.45 + Double(i) * 0.03, 0.45), tip: P(0.45 + Double(i) * 0.03, 0.6)) }
        XCTAssertTrue(HandRules.isRaisedOpenHand(wrist: wrist, fingers: open))
        let fist = (0..<4).map { i in (knuckle: P(0.45 + Double(i) * 0.03, 0.45), tip: P(0.45 + Double(i) * 0.03, 0.4)) }
        XCTAssertFalse(HandRules.isRaisedOpenHand(wrist: wrist, fingers: fist))
    }

    func testWhiteGainsMakePatchGrey() {
        let g = WhiteRules.gains(current: (2, 1, 1.5), patch: (0.6, 0.5, 0.4), maxGain: 4)!
        // patch × (new / old) is grey
        XCTAssertEqual(0.6 * g.r / 2, 0.5 * g.g / 1, accuracy: 0.001)
        XCTAssertEqual(0.4 * g.b / 1.5, 0.5 * g.g / 1, accuracy: 0.001)
        XCTAssertEqual(min(g.r, g.g, g.b), 1, accuracy: 0.001)
        XCTAssertNil(WhiteRules.gains(current: (1, 1, 1), patch: (0.01, 0.5, 0.5), maxGain: 4))
    }

    func testSeriesCountsAndText() {
        XCTAssertEqual(SeriesRules.count(.hdr), 3)
        XCTAssertEqual(SeriesProgress(kind: .night, taken: 2, total: 8).text, "Night 2 of 8")
    }
}
