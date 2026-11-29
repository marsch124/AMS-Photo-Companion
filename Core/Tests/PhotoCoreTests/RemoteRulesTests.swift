import XCTest
@testable import PhotoCore

final class RemoteRulesTests: XCTestCase {
    func testGridLines() {
        XCTAssertEqual(GridKind.lines(.golden), [0.382, 0.618])
        XCTAssertEqual(GridKind.lines(.cross), [0.5])
        XCTAssertEqual(GridKind.lines(.thirds).count, 2)
    }

    func testSetupCommandsOrder() {
        let s = Setup(name: "Night", kind: .night, timer: 3, zoom: 2)
        let c = s.commands()
        XCTAssertEqual(c.first, .mode(.photo))
        XCTAssertEqual(c[1], .photoKind(.night))
        XCTAssertEqual(c.last, .exposureBias(0))
        XCTAssertEqual(c.count, 10)
        var v = s; v.mode = .video
        XCTAssertFalse(v.commands().contains(.photoKind(.night)))
    }

    func testSetupFromState() {
        var st = CameraState(); st.timer = 5; st.zoom = 3; st.kind = .hdr
        let s = Setup(name: "x", from: st)
        XCTAssertEqual(s.timer, 5); XCTAssertEqual(s.kind, .hdr); XCTAssertEqual(s.zoom, 3)
    }

    func testBatteryWarning() {
        var a = CameraState(); a.battery = 16
        var b = a; b.battery = 15
        XCTAssertTrue(WarnRules.battery(old: a, new: b))
        XCTAssertTrue(WarnRules.battery(old: nil, new: b))
        XCTAssertFalse(WarnRules.battery(old: b, new: b))
        b.charging = true
        XCTAssertFalse(WarnRules.battery(old: a, new: b))
    }

    func testHeatWarning() {
        var a = CameraState(); a.heat = .fair
        var b = a; b.heat = .serious
        XCTAssertTrue(WarnRules.heat(old: a, new: b))
        XCTAssertFalse(WarnRules.heat(old: b, new: b))
        b.heat = .critical
        var c = a; c.heat = .serious
        XCTAssertFalse(WarnRules.heat(old: c, new: b))
    }
}
