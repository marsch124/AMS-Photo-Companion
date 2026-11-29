import XCTest
@testable import PhotoCore

final class GuideTests: XCTestCase {
    func testReleasesStartWithAppVersion() {
        XCTAssertFalse(Guide.releases.isEmpty)
        XCTAssertTrue(Guide.releases[0].version.hasPrefix(Guide.appVersion))
    }

    func testNoLineHasANewline() {
        var all = Guide.releases.flatMap(\.lines)
        all += Guide.parts.flatMap(\.lines)
        for l in all { XCTAssertFalse(l.contains("\n"), l) }
        for s in Guide.signs { XCTAssertFalse(s.meaning.contains("\n"), s.name) }
    }

    func testPartsHaveAtMostSixLines() {
        for p in Guide.parts { XCTAssertLessThanOrEqual(p.lines.count, 6, p.title) }
    }

    func testEverySignHasAMeaning() {
        for s in Guide.signs {
            XCTAssertFalse(s.meaning.trimmingCharacters(in: .whitespaces).isEmpty, s.name)
        }
    }
}
