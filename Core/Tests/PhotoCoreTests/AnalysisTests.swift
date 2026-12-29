import XCTest
@testable import PhotoCore

final class AnalysisTests: XCTestCase {
    func testHistogramAllBlack() {
        let h = Analysis.histogram([UInt8](repeating: 0, count: 64))
        XCTAssertEqual(h.count, 64)
        XCTAssertEqual(h[0], 255)
        XCTAssertTrue(h.dropFirst().allSatisfy { $0 == 0 })
    }

    func testZebraMarksOnlyBrightPixels() {
        var g = [UInt8](repeating: 100, count: 64)
        let bright = [0, 5, 9, 63]
        for i in bright { g[i] = 245 }
        g[10] = 244
        let f = Analysis.compute(gray: g, width: 8, height: 8, set: OverlaySet(histogram: false, zebra: true, peaking: false))
        let marked = (0..<64).filter { OverlayFrame.bit(f.zebra, $0) }
        XCTAssertEqual(marked, bright)
    }

    func testPeakingFindsVerticalEdgeNotFlat() {
        var g = [UInt8](repeating: 0, count: 64)
        for y in 0..<8 { for x in 4..<8 { g[y * 8 + x] = 255 } }
        let set = OverlaySet(histogram: false, zebra: false, peaking: true)
        let f = Analysis.compute(gray: g, width: 8, height: 8, set: set)
        XCTAssertTrue(OverlayFrame.bit(f.peaking, 3 * 8 + 3))
        XCTAssertTrue(OverlayFrame.bit(f.peaking, 3 * 8 + 4))
        XCTAssertFalse(OverlayFrame.bit(f.peaking, 3 * 8 + 1))
        let flat = Analysis.compute(gray: [UInt8](repeating: 128, count: 64), width: 8, height: 8, set: set)
        XCTAssertTrue((0..<64).allSatisfy { !OverlayFrame.bit(flat.peaking, $0) })
    }

    func testStillSharpMarksAHardEdgeNotASoftSlope() {
        let w = 40, h = 20
        // Left half black, right half white: a hard edge down the middle.
        var hard = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h { for x in 20..<w { hard[y * w + x] = 255 } }
        let f = Analysis.stillSharp(gray: hard, width: w, height: h)
        XCTAssertEqual(f.width, 20); XCTAssertEqual(f.height, 10)
        XCTAssertTrue(OverlayFrame.bit(f.peaking, 5 * 20 + 10))
        XCTAssertFalse(OverlayFrame.bit(f.peaking, 5 * 20 + 3))
        XCTAssertFalse(Analysis.nothingSharp(marks: Analysis.marks(in: f.peaking), points: 200))
        // The same step spread over the whole width: soft, no marks.
        var soft = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h { for x in 0..<w { soft[y * w + x] = UInt8(x * 6) } }
        let s = Analysis.stillSharp(gray: soft, width: w, height: h)
        XCTAssertEqual(Analysis.marks(in: s.peaking), 0)
        XCTAssertTrue(Analysis.nothingSharp(marks: 0, points: 200))
    }

    func testWorkSizeKeepsAspect() {
        XCTAssertTrue(Analysis.workSize(width: 1920, height: 1080) == (320, 180))
        XCTAssertTrue(Analysis.workSize(width: 1080, height: 1440) == (240, 320))
    }

    func testBurntShare() {
        var f = OverlayFrame(width: 8, height: 8, zebra: [UInt8](repeating: 0, count: 8))
        XCTAssertEqual(Analysis.burntShare(f), 0)
        f.zebra[0] = 0xFF; f.zebra[1] = 0xFF   // 16 of 64
        XCTAssertEqual(Analysis.burntShare(f), 0.25, accuracy: 1e-9)
        XCTAssertEqual(Analysis.burntShare(OverlayFrame(width: 8, height: 8)), 0)
    }

    func testDownsampleWithRowPadding() {
        // 4 × 2 picture, 6 bytes per row (2 padding bytes of 99)
        let buf: [UInt8] = [10, 11, 12, 13, 99, 99,
                            20, 21, 22, 23, 99, 99]
        let out = buf.withUnsafeBufferPointer {
            Analysis.downsample(luma: $0.baseAddress!, width: 4, height: 2, bytesPerRow: 6, toWidth: 2, toHeight: 2)
        }
        XCTAssertEqual(out, [10, 12, 20, 22])
    }
}
