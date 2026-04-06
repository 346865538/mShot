import CoreGraphics
import XCTest
@testable import mShot

final class CaptureSelectionTests: XCTestCase {
    func test_normalizedRectFromTopLeftToBottomRight() {
        let selection = CaptureSelection(start: CGPoint(x: 100, y: 100), end: CGPoint(x: 300, y: 300))

        XCTAssertEqual(selection.normalizedRect.origin.x, 100)
        XCTAssertEqual(selection.normalizedRect.origin.y, 100)
        XCTAssertEqual(selection.normalizedRect.size.width, 200)
        XCTAssertEqual(selection.normalizedRect.size.height, 200)
    }

    func test_normalizedRectFromBottomRightToTopLeft() {
        let selection = CaptureSelection(start: CGPoint(x: 300, y: 300), end: CGPoint(x: 100, y: 100))

        XCTAssertEqual(selection.normalizedRect.origin.x, 100)
        XCTAssertEqual(selection.normalizedRect.origin.y, 100)
        XCTAssertEqual(selection.normalizedRect.size.width, 200)
        XCTAssertEqual(selection.normalizedRect.size.height, 200)
    }

    func test_normalizedRectFromTopRightToBottomLeft() {
        let selection = CaptureSelection(start: CGPoint(x: 300, y: 100), end: CGPoint(x: 100, y: 300))

        XCTAssertEqual(selection.normalizedRect.origin.x, 100)
        XCTAssertEqual(selection.normalizedRect.origin.y, 100)
        XCTAssertEqual(selection.normalizedRect.size.width, 200)
        XCTAssertEqual(selection.normalizedRect.size.height, 200)
    }

    func test_isInvalidWhenWidthIsLessThanTwoPoints() {
        let selection = CaptureSelection(start: CGPoint(x: 100, y: 100), end: CGPoint(x: 101.5, y: 300))

        XCTAssertFalse(selection.isValid)
    }

    func test_isInvalidWhenHeightIsLessThanTwoPoints() {
        let selection = CaptureSelection(start: CGPoint(x: 100, y: 100), end: CGPoint(x: 300, y: 101.5))

        XCTAssertFalse(selection.isValid)
    }

    func test_clampedRectStaysWithinScreenBounds() {
        let selection = CaptureSelection(start: CGPoint(x: -20, y: 100), end: CGPoint(x: 400, y: 950))
        let screenBounds = CGRect(x: 0, y: 0, width: 1440, height: 900)

        let clamped = selection.clamped(to: screenBounds)

        XCTAssertEqual(clamped.origin.x, 0)
        XCTAssertEqual(clamped.origin.y, 100)
        XCTAssertEqual(clamped.maxY, 900)
        XCTAssertEqual(clamped.size.width, 400)
        XCTAssertEqual(clamped.size.height, 800)
    }
}
