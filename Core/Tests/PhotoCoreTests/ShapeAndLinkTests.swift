import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PhotoCore

/// 0.2: picture shapes and the Stream Deck links.
final class ShapeAndLinkTests: XCTestCase {
    func testShapeKeepsTheMiddleAndFollowsThePicture() {
        XCTAssertEqual(AspectRatio.sixteenNine.keep(width: 4000, height: 3000), CGRect(x: 0, y: 375, width: 4000, height: 2250))
        XCTAssertEqual(AspectRatio.sixteenNine.keep(width: 3000, height: 4000), CGRect(x: 375, y: 0, width: 2250, height: 4000))
        XCTAssertEqual(AspectRatio.square.keep(width: 4000, height: 3000), CGRect(x: 500, y: 0, width: 3000, height: 3000))
        XCTAssertEqual(AspectRatio.fourThree.keep(width: 4000, height: 3000), CGRect(x: 0, y: 0, width: 4000, height: 3000))
        XCTAssertEqual(AspectRatio.fourThree.next, .sixteenNine)
        XCTAssertEqual(AspectRatio.square.next, .fourThree)
    }

    func testCropCutsAPhotoFile() throws {
        let ctx = CGContext(data: nil, width: 400, height: 300, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.setFillColor(CGColor(red: 1, green: 0.7, blue: 0.1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
        let out = NSMutableData()
        let dst = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dst, ctx.makeImage()!, nil); XCTAssertTrue(CGImageDestinationFinalize(dst))
        let cut = AspectRatio.square.crop(out as Data)
        let img = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(cut as CFData, nil)!, 0, nil)!
        XCTAssertEqual([img.width, img.height], [300, 300])
        XCTAssertEqual(AspectRatio.fourThree.crop(out as Data), out as Data)
        XCTAssertEqual(AspectRatio.square.crop(Data([1, 2, 3])), Data([1, 2, 3]))
    }

    func testLinksBecomeCommands() {
        var s = CameraState()
        s.zoom = 2; s.minZoom = 0.5; s.maxZoom = 10; s.timer = 3; s.exposureBias = 0; s.shape = .sixteenNine
        func a(_ u: String) -> PhotoLink.Action? { PhotoLink.action(URL(string: u)!, state: s) }
        XCTAssertEqual(a("amsphoto://shutter"), .command(.shutter))
        // The held Shutter key (0.3): a 3-second timer just for this shot; odd numbers fall back to the plain shutter.
        XCTAssertEqual(a("amsphoto://shutter/3"), .command(.timedShutter(3)))
        XCTAssertEqual(a("amsphoto://shutter/7"), .command(.shutter))
        XCTAssertEqual(ShootRules.holdTimer, 3)
        XCTAssertEqual(a("amsphoto://zoom/in"), .command(.setZoom(2.5)))
        XCTAssertEqual(a("amsphoto://zoom/0.5"), .command(.setZoom(0.5)))
        XCTAssertEqual(a("amsphoto://zoom/50"), .command(.setZoom(10)))
        XCTAssertEqual(a("amsphoto://timer/next"), .command(.timer(10)))
        XCTAssertEqual(a("amsphoto://mode/video"), .command(.mode(.video)))
        XCTAssertEqual(a("amsphoto://aspect/next"), .command(.aspect(.square)))
        XCTAssertEqual(a("amsphoto://aspect/1:1"), .command(.aspect(.square)))
        XCTAssertEqual(a("amsphoto://lock"), .command(.lock(true)))
        XCTAssertEqual(a("amsphoto://photos"), .photos)
        XCTAssertNil(a("amsphoto://nothing"))
        XCTAssertNil(a("https://example.com/shutter"))
        if case let .command(.exposureBias(b))? = a("amsphoto://brighter") { XCTAssertEqual(b, 1.0 / 3, accuracy: 0.001) } else { XCTFail() }
    }
}

final class ShutterClickTests: XCTestCase {
    func testClicksOncePerPhotoNeverOnFirstState() {
        var a = CameraState(); a.clicks = 4; a.photosTaken = 4
        var b = a; b.clicks = 7
        XCTAssertEqual(ShootRules.newShots(old: nil, new: a), 0)      // just connected
        XCTAssertEqual(ShootRules.newShots(old: a, new: b), 3)
        XCTAssertEqual(ShootRules.newShots(old: b, new: a), 0)        // never negative
        var old = CameraState(); old.photosTaken = 2                  // iPhone before 0.4
        var new = old; new.photosTaken = 3
        XCTAssertEqual(ShootRules.newShots(old: old, new: new), 1)
    }
}
