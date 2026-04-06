import AppKit
import CoreGraphics
import XCTest
import SwiftUI
@testable import mShot

private struct StubLLMConfigStore: LLMConfigStore {
    func loadConfig() throws -> LLMConfig { .empty }
    func saveConfig(_ config: LLMConfig) throws {}
}

private struct StubHotkeySettingsStore: HotkeySettingsStore {
    func loadHotkeySettings() throws -> HotkeySettings { .init(capture: nil, ocr: nil, colorPick: nil) }
    func saveHotkeySettings(_ settings: HotkeySettings) throws {}
}

@MainActor
private final class StubGlobalHotkeyService: GlobalHotkeyApplying {
    func apply(
        capture: HotkeyBinding?,
        ocr: HotkeyBinding?,
        colorPick: HotkeyBinding?,
        onCapture: @escaping HotkeyAction,
        onOCR: @escaping HotkeyAction,
        onColorPick: @escaping HotkeyAction
    ) throws {}

    nonisolated deinit {}
}

private struct StubPermissionService: PermissionService {
    func isScreenCaptureAuthorized() -> Bool { true }
    func requestScreenCaptureAccess() -> Bool { true }
    func openScreenRecordingSettings() {}
}

private final class StubMainWindowController: MainWindowControlling {
    func hideMainWindow() {}
    func showMainWindow() {}
    nonisolated deinit {}
}

private struct StubScreenCaptureService: ScreenCaptureService {
    func capture(rect: CGRect, on displayID: CGDirectDisplayID, screenFrame: CGRect) throws -> CGImage {
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil,
                width: 2,
                height: 2,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ),
              let image = context.makeImage() else {
            throw ScreenCaptureError.captureFailed
        }
        return image
    }
}

private struct StubImageExportService: ImageExportService {
    func save(cgImage: CGImage, to directory: URL?, filename: String?) throws -> URL {
        URL(fileURLWithPath: "/tmp/dummy.png")
    }
}

private struct StubClipboardService: ClipboardService {
    func copy(_ image: NSImage) -> Bool { true }
    func copyText(_ text: String) -> Bool { true }
}

private struct StubTextRecognitionService: TextRecognitionService {
    func recognizeText(in image: CGImage) async throws -> String { "" }
}

@MainActor
private final class StubOverlayController: SelectionOverlayControlling {
    func presentOverlay(handler: SelectionOverlaySessionHandler, mode: SelectionOverlayMode) throws {}
    func dismissOverlay() {}
    nonisolated deinit {}
}

@MainActor
final class MainWindowViewInitializationTests: XCTestCase {
    func test_mainWindowViewCanInitializeWithConfigStore() {
        let coordinator = CaptureCoordinator(
            permissionService: StubPermissionService(),
            mainWindowController: StubMainWindowController(),
            screenCaptureService: StubScreenCaptureService(),
            imageExportService: StubImageExportService(),
            clipboardService: StubClipboardService(),
            textRecognitionService: StubTextRecognitionService(),
            selectionOverlayController: StubOverlayController()
        )

        let view = MainWindowView(
            coordinator: coordinator,
            configStore: StubLLMConfigStore(),
            hotkeyStore: StubHotkeySettingsStore(),
            hotkeyService: StubGlobalHotkeyService(),
            hasDownloadsAccess: true
        )

        XCTAssertTrue(view.coordinator === coordinator)
        XCTAssertTrue(view.hasDownloadsAccess)
    }

    func test_mainWindowViewCanInitializeWithModernizedDependencies() {
        let coordinator = CaptureCoordinator(
            permissionService: StubPermissionService(),
            mainWindowController: StubMainWindowController(),
            screenCaptureService: StubScreenCaptureService(),
            imageExportService: StubImageExportService(),
            clipboardService: StubClipboardService(),
            textRecognitionService: StubTextRecognitionService(),
            selectionOverlayController: StubOverlayController()
        )

        let view = MainWindowView(
            coordinator: coordinator,
            configStore: StubLLMConfigStore(),
            hotkeyStore: StubHotkeySettingsStore(),
            hotkeyService: StubGlobalHotkeyService(),
            hasDownloadsAccess: true
        )

        XCTAssertNotNil(view.body)
    }
}
