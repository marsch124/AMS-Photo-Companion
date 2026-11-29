import XCTest
@testable import PhotoCore

final class RulesTests: XCTestCase {
    func testLensButtons() {
        XCTAssertEqual(LensRules.buttons(hasUltraWide: true, teleFactors: [5]).map(\.factor), [0.5, 1, 2, 5])
        XCTAssertEqual(LensRules.buttons(hasUltraWide: false, teleFactors: []).map(\.factor), [1, 2])
    }

    func testLensLabels() {
        XCTAssertEqual(LensRules.label(0.5), ".5")
        XCTAssertEqual(LensRules.label(1, selected: true), "1×")
        XCTAssertEqual(LensRules.label(2), "2")
    }

    func testLensSelectedAndDeviceZoom() {
        let lenses = LensRules.buttons(hasUltraWide: true, teleFactors: [5])
        XCTAssertEqual(LensRules.selected(zoom: 3, in: lenses)?.factor, 2)
        XCTAssertEqual(LensRules.deviceZoom(display: 1, multiplier: 0.5), 2, accuracy: 1e-9)
    }

    func testShutterText() {
        XCTAssertEqual(ProRules.shutterText(1.0 / 250), "1/250")
        XCTAssertEqual(ProRules.shutterText(0.5), "0.5 s")
        XCTAssertEqual(ProRules.shutterText(1), "1 s")
    }

    func testShutterStopsInRangeAndSorted() {
        let range = (1.0 / 1000)...(1.0 / 30)
        let s = ProRules.shutterStops(in: range)
        XCTAssertFalse(s.isEmpty)
        XCTAssertTrue(s.allSatisfy { $0 >= range.lowerBound * 0.999 && $0 <= range.upperBound * 1.001 })
        XCTAssertEqual(s, s.sorted())
    }

    func testBiasAndKelvinText() {
        XCTAssertEqual(ProRules.biasText(0), "0")
        XCTAssertEqual(ProRules.biasText(0.66), "+0.7")
        XCTAssertEqual(ProRules.biasText(-1.3), "\u{2212}1.3")
        XCTAssertEqual(ProRules.kelvinText(5520), "5500 K")
    }

    func testSensorPoint() {
        let cases: [(Double, Double, Double)] = [(0, 0.2, 0.1), (90, 0.1, 0.8), (180, 0.8, 0.9), (270, 0.9, 0.2)]
        for (angle, ex, ey) in cases {
            let p = PointRules.sensorPoint(x: 0.2, y: 0.1, rotation: angle)
            XCTAssertEqual(p.x, ex, accuracy: 1e-9, "x at \(angle)")
            XCTAssertEqual(p.y, ey, accuracy: 1e-9, "y at \(angle)")
        }
    }

    func testLevelTilt() {
        XCTAssertEqual(LevelRules.tilt(gravityX: 0, gravityY: -1) ?? 99, 0, accuracy: 1e-9)
        let lean = LevelRules.tilt(gravityX: 0.1, gravityY: -1)
        XCTAssertNotNil(lean)
        XCTAssertNotEqual(lean, 0)
        XCTAssertLessThan(abs(lean ?? 99), 45)
        XCTAssertEqual(LevelRules.tilt(gravityX: 1, gravityY: 0) ?? 99, 0, accuracy: 1e-6)
        XCTAssertNil(LevelRules.tilt(gravityX: 0, gravityY: 0))
    }

    func testIsLevel() {
        XCTAssertTrue(LevelRules.isLevel(0.5))
        XCTAssertTrue(LevelRules.isLevel(-0.5))
        XCTAssertFalse(LevelRules.isLevel(3))
    }

    func testShootClockAndInterval() {
        XCTAssertEqual(ShootRules.clock(7), "0:07")
        XCTAssertEqual(ShootRules.clock(3909), "1:05:09")
        XCTAssertEqual(ShootRules.intervalText(5), "every 5 s")
        XCTAssertEqual(ShootRules.intervalText(300), "every 5 min")
    }
}
