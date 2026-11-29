import XCTest
@testable import PhotoCore

final class WireTests: XCTestCase {
    func testFrameAndHeaderRoundTrip() {
        let payload = Data([1, 2, 3, 4, 5, 6])
        let f = Wire.frame(.photo, payload)
        XCTAssertEqual(f.count, Wire.headerSize + 6)
        let h = Wire.header(f)
        XCTAssertEqual(h?.kind, .photo)
        XCTAssertEqual(h?.length, 6)
        XCTAssertEqual(Data(f.dropFirst(Wire.headerSize)), payload)
    }

    func testHeaderRejectsUnknownKindAndTooBigLength() {
        XCTAssertNil(Wire.header(Data([99, 0, 0, 0, 1])))
        XCTAssertNil(Wire.header(Data([1, 0, 0])))
        let big = UInt32(Wire.maxPayload + 1).bigEndianBytes
        XCTAssertNil(Wire.header(Data([1] + big)))
        let ok = UInt32(Wire.maxPayload).bigEndianBytes
        XCTAssertNotNil(Wire.header(Data([1] + ok)))
    }

    private func roundTrip(_ m: Message, file: StaticString = #filePath, line: UInt = #line) {
        let framed = Wire.encode(m)
        let h = Wire.header(framed)
        XCTAssertEqual(h?.kind, .message, file: file, line: line)
        let back = Wire.decodeMessage(Data(framed.dropFirst(Wire.headerSize)))
        XCTAssertEqual(back, m, file: file, line: line)
    }

    func testHelloRoundTrip() { roundTrip(.hello(Hello(deviceName: "Martin's iPhone", role: .camera))) }
    func testStateRoundTrip() { roundTrip(.state(CameraState())) }
    func testNoteRoundTrip() { roundTrip(.note("Saved in the iPhone's Photos")) }

    func testCommandsRoundTrip() {
        let cmds: [Command] = [
            .shutter, .setZoom(2.5), .focus(x: 0.25, y: 0.75), .iso(nil), .iso(400),
            .overlays(OverlaySet(histogram: false, zebra: true, peaking: true)), .mode(.timelapse),
        ]
        for c in cmds { roundTrip(.command(c)) }
    }

    func testParameterSetsRoundTrip() {
        let sets = [Data([0, 0, 0, 1, 0x67, 1, 2]), Data([0x68, 9])]
        XCTAssertEqual(Wire.decodeParameterSets(Wire.encodeParameterSets(sets)), sets)
        XCTAssertNil(Wire.decodeParameterSets(Data([2, 0, 5, 1])))
    }

    func testVideoFrameRoundTrip() {
        let bytes = Data([9, 8, 7, 6])
        let enc = Wire.encodeVideoFrame(keyFrame: true, micros: 123_456_789_012, data: bytes)
        let d = Wire.decodeVideoFrame(enc)
        XCTAssertEqual(d?.keyFrame, true)
        XCTAssertEqual(d?.micros, 123_456_789_012)
        XCTAssertEqual(d.map { Data($0.data) }, bytes)
        let d2 = Wire.decodeVideoFrame(Wire.encodeVideoFrame(keyFrame: false, micros: 5, data: bytes))
        XCTAssertEqual(d2?.keyFrame, false)
    }

    func testPhotoFileRoundTripWithNonAscii() {
        let p = PhotoFile(name: "Åsa-1.heic", data: Data([1, 2, 3, 255]))
        XCTAssertEqual(PhotoFile.decode(p.encoded()), p)
        XCTAssertNil(PhotoFile.decode(Data([0])))
    }

    func testOverlayFrameAllParts() {
        let f = OverlayFrame(width: 8, height: 8, histogram: [UInt8](repeating: 7, count: 64),
                             zebra: [UInt8](repeating: 1, count: 8), peaking: [UInt8](repeating: 2, count: 8))
        XCTAssertEqual(OverlayFrame.decode(f.encoded()), f)
    }

    func testOverlayFrameOnlyHistogram() {
        let f = OverlayFrame(width: 8, height: 8, histogram: [UInt8](repeating: 3, count: 64))
        let d = OverlayFrame.decode(f.encoded())
        XCTAssertEqual(d, f)
        XCTAssertTrue(d?.zebra.isEmpty ?? false)
    }

    func testOverlayFrameRejectsTruncated() {
        let f = OverlayFrame(width: 8, height: 8, histogram: [UInt8](repeating: 7, count: 64),
                             zebra: [UInt8](repeating: 1, count: 8))
        XCTAssertNil(OverlayFrame.decode(f.encoded().dropLast()))
        XCTAssertNil(OverlayFrame.decode(Data([0, 8])))
    }
}
