import Foundation
import XCTest
@testable import mShot

final class FilenameBuilderTests: XCTestCase {
    func test_buildsExpectedFilename() {
        var components = DateComponents()
        components.year = 2026
        components.month = 3
        components.day = 25
        components.hour = 14
        components.minute = 5
        components.second = 9
        components.calendar = Calendar(identifier: .gregorian)
        components.timeZone = TimeZone(secondsFromGMT: 0)

        let date = try! XCTUnwrap(components.date)

        XCTAssertEqual(
            FilenameBuilder.build(date: date),
            "Screenshot-2026-03-25-14-05-09.png"
        )
    }
}
