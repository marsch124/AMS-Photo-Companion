import XCTest
@testable import PhotoCore

final class Rules06Tests: XCTestCase {
    func testSteadiness() {
        XCTAssertEqual(StillRules.steadiness(rotationRate: 0), 1)
        XCTAssertEqual(StillRules.steadiness(rotationRate: 1), 0)
        XCTAssertEqual(StillRules.word(0.9), "Still")
        XCTAssertEqual(StillRules.word(0.2), "Moving")
    }

    func testMovementInsideTheBoxOnly() {
        let w = 10, h = 10
        let before = [UInt8](repeating: 100, count: w * h)
        var after = before
        for y in 0..<3 { for x in 0..<3 { after[y * w + x] = 200 } }   // top-left corner changes
        let topLeft = Box(x: 0, y: 0, w: 0.5, h: 0.5)
        let bottomRight = Box(x: 0.5, y: 0.5, w: 0.5, h: 0.5)
        XCTAssertTrue(MotionRules.moved(previous: before, current: after, width: w, height: h, box: topLeft, sensitivity: 2))
        XCTAssertFalse(MotionRules.moved(previous: before, current: after, width: w, height: h, box: bottomRight, sensitivity: 3))
    }

    func testFramingHints() {
        XCTAssertEqual(FramingRules.hint(faces: []).people, 0)
        XCTAssertEqual(FramingRules.hint(faces: [Box(x: 0.01, y: 0.3, w: 0.1, h: 0.1)]).text, "Step left")
        XCTAssertEqual(FramingRules.hint(faces: [Box(x: 0.9, y: 0.3, w: 0.08, h: 0.1)]).text, "Step right")
        let two = FramingRules.hint(faces: [Box(x: 0.3, y: 0.3, w: 0.1, h: 0.1), Box(x: 0.6, y: 0.3, w: 0.1, h: 0.1)])
        XCTAssertTrue(two.allIn)
        XCTAssertEqual(two.text, "All 2 in")
    }

    func testFrameRates() {
        XCTAssertEqual(FrameRateRules.available(maxRate: 60), [24, 30, 60])
        XCTAssertEqual(FrameRateRules.slowFactor(240), 8)
        XCTAssertEqual(FrameRateRules.previewEvery(120), 4)
        XCTAssertFalse(FrameRateRules.isSlowMotion(60))
    }

    func testBlurAndBin() {
        XCTAssertEqual(BlurRules.aperture(0), 8)
        XCTAssertEqual(BlurRules.aperture(1), 1.4, accuracy: 0.001)
        XCTAssertEqual(BinRules.adding(["a", "b"], to: ["b"]), ["b", "a"])
        XCTAssertEqual(BinRules.line(1), "1 photo binned on the iPad")
        XCTAssertEqual(BinRules.lineHere(3), "3 photos binned here")
    }

    func testNewCommandsTravel() throws {
        let cmds: [Command] = [.motionWatch(MotionWatch(box: Box(x: 0.1, y: 0.2, w: 0.3, h: 0.4), sensitivity: 3)),
                               .track(x: 0.5, y: 0.5), .frameRate(240), .blur(0.7), .binPhotos(["IMG_1.heic"])]
        for c in cmds {
            let back = Wire.decodeMessage(try JSONEncoder().encode(Message.command(c)))
            XCTAssertEqual(back, .command(c))
        }
        // An older iPhone's state (no 0.6 fields) still reads.
        var old = CameraState(); old.holdStill = nil
        let data = try JSONEncoder().encode(old)
        XCTAssertNil(try JSONDecoder().decode(CameraState.self, from: data).framing)
    }
}
