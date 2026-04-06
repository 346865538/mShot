import CoreGraphics
import XCTest
@testable import mShot

@MainActor
private final class RecordingSessionHandler: SelectionOverlaySessionHandler {
    private(set) var selectedRects: [CGRect] = []
    private(set) var selectedScreenFrames: [CGRect] = []
    private(set) var selectedDisplayIDs: [CGDirectDisplayID] = []
    private(set) var cancelCallCount = 0

    func didSelect(rect: CGRect, screenFrame: CGRect, displayID: CGDirectDisplayID) {
        selectedRects.append(rect)
        selectedScreenFrames.append(screenFrame)
        selectedDisplayIDs.append(displayID)
    }

    func didCancelSelection() {
        cancelCallCount += 1
    }

    nonisolated deinit {}
}

@MainActor
private final class FakeSelectionOverlayWindow: SelectionOverlayWindowing {
    var onEscape: (() -> Void)?
    private(set) var closeCallCount = 0

    func close() {
        closeCallCount += 1
    }

    nonisolated deinit {}
}

final class SelectionOverlayControllerTests: XCTestCase {
    @MainActor
    func test_mouseUpWithValidSelectionReportsDidSelectOnce() {
        let handler = RecordingSessionHandler()
        let window = FakeSelectionOverlayWindow()
        let controller = DefaultSelectionOverlayController(makeWindow: { _ in window })

        try? controller.presentOverlay(handler: handler, mode: .region)
        controller.handleCompletedSelection(
            CaptureSelection(start: CGPoint(x: 10, y: 20), end: CGPoint(x: 110, y: 220)),
            screenBounds: CGRect(x: 0, y: 0, width: 1440, height: 900)
        )

        XCTAssertEqual(handler.selectedRects.count, 1)
        XCTAssertEqual(handler.selectedScreenFrames.count, 1)
        XCTAssertEqual(handler.selectedDisplayIDs.count, 1)
        XCTAssertEqual(handler.cancelCallCount, 0)
        XCTAssertEqual(handler.selectedRects.first, CGRect(x: 10, y: 20, width: 100, height: 200))
        XCTAssertNotEqual(handler.selectedScreenFrames.first, .zero)
        XCTAssertEqual(window.closeCallCount, 1)
        XCTAssertNil(controller.window)
    }

    @MainActor
  func test_mouseUpWithInvalidSelectionReportsCancelOnce() {
        let handler = RecordingSessionHandler()
        let window = FakeSelectionOverlayWindow()
        let controller = DefaultSelectionOverlayController(makeWindow: { _ in window })

        try? controller.presentOverlay(handler: handler, mode: .region)
        controller.handleCompletedSelection(
            CaptureSelection(start: CGPoint(x: 10, y: 20), end: CGPoint(x: 11, y: 220)),
            screenBounds: CGRect(x: 0, y: 0, width: 1440, height: 900)
        )

        XCTAssertEqual(handler.selectedRects.count, 0)
        XCTAssertEqual(handler.cancelCallCount, 1)
        XCTAssertEqual(window.closeCallCount, 1)
        XCTAssertNil(controller.window)
    }

    @MainActor
  func test_escapeAfterSelectionDoesNotEmitSecondTerminalEvent() {
        let handler = RecordingSessionHandler()
        let window = FakeSelectionOverlayWindow()
        let controller = DefaultSelectionOverlayController(makeWindow: { _ in window })

        try? controller.presentOverlay(handler: handler, mode: .region)
        controller.handleCompletedSelection(
            CaptureSelection(start: CGPoint(x: 10, y: 20), end: CGPoint(x: 110, y: 220)),
            screenBounds: CGRect(x: 0, y: 0, width: 1440, height: 900)
        )
        controller.handleCancel()

        XCTAssertEqual(handler.selectedRects.count, 1)
        XCTAssertEqual(handler.cancelCallCount, 0)
        XCTAssertEqual(window.closeCallCount, 1)
    }

    @MainActor
  func test_escapeCancelsSessionAndDismissesWindow() {
        let handler = RecordingSessionHandler()
        let window = FakeSelectionOverlayWindow()
        let controller = DefaultSelectionOverlayController(makeWindow: { _ in window })

        try? controller.presentOverlay(handler: handler, mode: .region)
        controller.handleCancel()

        XCTAssertEqual(handler.selectedRects.count, 0)
        XCTAssertEqual(handler.cancelCallCount, 1)
        XCTAssertEqual(window.closeCallCount, 1)
        XCTAssertNil(controller.window)
    }
}
