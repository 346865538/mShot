import AppKit
import CoreGraphics
import Foundation
import XCTest
@testable import mShot

private final class StubPermissionService: PermissionService {
    private var authorizationChecks: [Bool]
    private let requestAccessResult: Bool
    private(set) var requestCallCount = 0

    init(authorizationChecks: [Bool], requestAccessResult: Bool = false) {
        self.authorizationChecks = authorizationChecks
        self.requestAccessResult = requestAccessResult
    }

    convenience init(isAuthorized: Bool, requestAccessResult: Bool = false) {
        self.init(authorizationChecks: [isAuthorized], requestAccessResult: requestAccessResult)
    }

    func isScreenCaptureAuthorized() -> Bool {
        if authorizationChecks.count > 1 {
            return authorizationChecks.removeFirst()
        }

        return authorizationChecks.first ?? false
    }

    func requestScreenCaptureAccess() -> Bool {
        requestCallCount += 1
        return requestAccessResult
    }

    func openScreenRecordingSettings() {}

    nonisolated deinit {}
}

private final class StubMainWindowController: MainWindowControlling {
    private(set) var hideCalled = false
    private(set) var showCalled = false

    func hideMainWindow() {
        hideCalled = true
    }

    func showMainWindow() {
        showCalled = true
    }

    nonisolated deinit {}
}

private final class StubOverlayController: SelectionOverlayControlling {
    private(set) var presentCallCount = 0
    private(set) var dismissCallCount = 0
    private(set) var lastMode: SelectionOverlayMode?
    var onPresent: ((SelectionOverlaySessionHandler) -> Void)?
    var presentError: Error?

    func presentOverlay(handler: SelectionOverlaySessionHandler, mode: SelectionOverlayMode) throws {
        presentCallCount += 1
        lastMode = mode
        if let presentError {
            throw presentError
        }
        onPresent?(handler)
    }

    func dismissOverlay() {
        dismissCallCount += 1
    }

    nonisolated deinit {}
}

private struct DummyScreenCaptureService: ScreenCaptureService {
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

private struct DummyImageExportService: ImageExportService {
    func save(cgImage: CGImage, to directory: URL?, filename: String?) throws -> URL {
        URL(fileURLWithPath: "/tmp/dummy.png")
    }
}

private struct DummyClipboardService: ClipboardService {
    func copy(_ image: NSImage) -> Bool {
        true
    }

    func copyText(_ text: String) -> Bool {
        true
    }
}

private struct DummyClipboardFailureService: ClipboardService {
    func copy(_ image: NSImage) -> Bool {
        false
    }

    func copyText(_ text: String) -> Bool {
        false
    }
}

private final class RecordingClipboardService: ClipboardService {
    var imageCopyResult = true
    var textCopyResult = true
    private(set) var copiedImages: [NSImage] = []
    private(set) var copiedTexts: [String] = []

    func copy(_ image: NSImage) -> Bool {
        copiedImages.append(image)
        return imageCopyResult
    }

    func copyText(_ text: String) -> Bool {
        copiedTexts.append(text)
        return textCopyResult
    }

    nonisolated deinit {}
}

private struct StubSinglePixelScreenCaptureService: ScreenCaptureService {
    let image: CGImage

    func capture(rect: CGRect, on displayID: CGDirectDisplayID, screenFrame: CGRect) throws -> CGImage {
        image
    }
}

private func makeSinglePixelImage(r: UInt8, g: UInt8, b: UInt8) -> CGImage {
    let rgba = Data([r, g, b, 255]) as CFData
    let provider = CGDataProvider(data: rgba)!
    let bitmapInfo = CGBitmapInfo(rawValue:
        CGImageAlphaInfo.premultipliedLast.rawValue |
        CGBitmapInfo.byteOrder32Big.rawValue
    )

    return CGImage(
        width: 1,
        height: 1,
        bitsPerComponent: 8,
        bitsPerPixel: 32,
        bytesPerRow: 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: bitmapInfo,
        provider: provider,
        decode: nil,
        shouldInterpolate: false,
        intent: .defaultIntent
    )!
}

private struct StubTextRecognitionService: TextRecognitionService {
    let result: Result<String, Error>
    let delayNanoseconds: UInt64

    init(result: Result<String, Error>, delayNanoseconds: UInt64 = 0) {
        self.result = result
        self.delayNanoseconds = delayNanoseconds
    }

    func recognizeText(in image: CGImage) async throws -> String {
        if delayNanoseconds > 0 {
            try? await Task.sleep(nanoseconds: delayNanoseconds)
        }
        return try result.get()
    }
}

private final class StubLLMConfigStore: LLMConfigStore {
    var loadResult: Result<LLMConfig, Error>

    init(loadResult: Result<LLMConfig, Error>) {
        self.loadResult = loadResult
    }

    func loadConfig() throws -> LLMConfig {
        try loadResult.get()
    }

    func saveConfig(_ config: LLMConfig) throws {}

    nonisolated deinit {}
}

private final class StubLLMTranslationService: LLMTranslationService {
    var callCount = 0
    var lastText: String?
    var lastConfig: LLMConfig?
    let result: Result<String, Error>
    let delayNanoseconds: UInt64

    init(result: Result<String, Error>, delayNanoseconds: UInt64 = 0) {
        self.result = result
        self.delayNanoseconds = delayNanoseconds
    }

    func translate(text: String, config: LLMConfig) async throws -> String {
        callCount += 1
        lastText = text
        lastConfig = config
        if delayNanoseconds > 0 {
            try? await Task.sleep(nanoseconds: delayNanoseconds)
        }
        return try result.get()
    }

    nonisolated deinit {}
}

final class CaptureCoordinatorTests: XCTestCase {
    @MainActor
    func test_minimalAppTypeCanDeallocate() {
        var probe: MinimalDeinitProbe? = MinimalDeinitProbe()

        XCTAssertNotNil(probe)
        probe = nil
    }

    @MainActor
    func test_initStartsIdle() {
        let permission = StubPermissionService(isAuthorized: false)
        var coordinator: CaptureCoordinator? = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: StubMainWindowController(),
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            textRecognitionService: StubTextRecognitionService(result: .success("")),
            selectionOverlayController: StubOverlayController()
        )

        XCTAssertEqual(coordinator?.state, .idle)
        coordinator = nil
    }

    @MainActor
    func test_startCapturePresentsOverlayWhenPermissionGranted() {
        let permission = StubPermissionService(isAuthorized: true)
        let window = StubMainWindowController()
        let overlay = StubOverlayController()
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: window,
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            selectionOverlayController: overlay
        )

        coordinator.startCapture()

        XCTAssertTrue(window.hideCalled)
        XCTAssertEqual(overlay.presentCallCount, 1)
        XCTAssertEqual(coordinator.state, .selecting)
    }

    @MainActor
    func test_startCaptureDoesNotPresentOverlayWhenPermissionDenied() {
        let permission = StubPermissionService(isAuthorized: false)
        let window = StubMainWindowController()
        let overlay = StubOverlayController()
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: window,
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            selectionOverlayController: overlay
        )

        coordinator.startCapture()

        XCTAssertEqual(overlay.presentCallCount, 0)
        XCTAssertFalse(window.hideCalled)
        XCTAssertEqual(coordinator.state, .permissionDenied)
    }

    @MainActor
    func test_startCaptureDoesNotPresentOverlayWhenRestartIsRequired() {
        let permission = StubPermissionService(authorizationChecks: [false, true], requestAccessResult: false)
        let window = StubMainWindowController()
        let overlay = StubOverlayController()
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: window,
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            selectionOverlayController: overlay
        )

        coordinator.prepareOnLaunch()
        coordinator.refreshPermissionStatus()
        coordinator.startCapture()

        XCTAssertEqual(overlay.presentCallCount, 0)
        XCTAssertFalse(window.hideCalled)
        XCTAssertEqual(coordinator.state, .needsRestartToApplyPermission)
    }

    @MainActor
    func test_didCancelSelectionDismissesOverlayAndReturnsReady() {
        let permission = StubPermissionService(isAuthorized: true)
        let window = StubMainWindowController()
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            handler.didCancelSelection()
        }
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: window,
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            selectionOverlayController: overlay
        )

        coordinator.startCapture()

        XCTAssertEqual(overlay.dismissCallCount, 1)
        XCTAssertTrue(window.showCalled)
        XCTAssertEqual(coordinator.state, .ready)
    }

    @MainActor
    func test_didSelectDismissesOverlayAndReturnsReady() {
        let permission = StubPermissionService(isAuthorized: true)
        let window = StubMainWindowController()
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            handler.didSelect(
                rect: CGRect(x: 10, y: 20, width: 300, height: 200),
                screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                displayID: CGMainDisplayID()
            )
        }
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: window,
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            selectionOverlayController: overlay
        )

        coordinator.startCapture()

        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline, overlay.dismissCallCount == 0 {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        XCTAssertEqual(overlay.dismissCallCount, 1)
        XCTAssertTrue(window.showCalled)
        XCTAssertEqual(coordinator.state, .ready)
    }

    @MainActor
    func test_didSelectSetsSavedMessageWhenClipboardCopySucceeds() {
        let permission = StubPermissionService(isAuthorized: true)
        let window = StubMainWindowController()
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            handler.didSelect(
                rect: CGRect(x: 10, y: 20, width: 300, height: 200),
                screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                displayID: CGMainDisplayID()
            )
        }

        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: window,
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            selectionOverlayController: overlay
        )

        coordinator.startCapture()

        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline, coordinator.userMessage == nil {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        XCTAssertEqual(coordinator.userMessage, "已保存: dummy.png")
    }

    @MainActor
    func test_didSelectSetsClipboardFailureMessageWhenCopyFails() {
        let permission = StubPermissionService(isAuthorized: true)
        let window = StubMainWindowController()
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            handler.didSelect(
                rect: CGRect(x: 10, y: 20, width: 300, height: 200),
                screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                displayID: CGMainDisplayID()
            )
        }

        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: window,
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardFailureService(),
            selectionOverlayController: overlay
        )

        coordinator.startCapture()

        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline, coordinator.userMessage == nil {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        XCTAssertEqual(coordinator.userMessage, "已保存，但无法复制到剪贴板")
    }

    @MainActor
    func test_startOCRCaptureShowsProgressAndRecognizedText() {
        let permission = StubPermissionService(isAuthorized: true)
        let window = StubMainWindowController()
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            handler.didSelect(
                rect: CGRect(x: 10, y: 20, width: 300, height: 200),
                screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                displayID: CGMainDisplayID()
            )
        }

        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: window,
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            textRecognitionService: StubTextRecognitionService(
                result: .success("识别结果文本"),
                delayNanoseconds: 200_000_000
            ),
            selectionOverlayController: overlay
        )

        coordinator.startOCRCapture()

        let progressDeadline = Date().addingTimeInterval(1)
        while Date() < progressDeadline, coordinator.ocrDisplayText != "OCR识别中" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        XCTAssertEqual(coordinator.ocrDisplayText, "OCR识别中")

        let resultDeadline = Date().addingTimeInterval(1)
        while Date() < resultDeadline, coordinator.ocrDisplayText != "识别结果文本" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        XCTAssertEqual(coordinator.ocrDisplayText, "识别结果文本")
        XCTAssertEqual(coordinator.userMessage, "已保存: dummy.png")
    }

    @MainActor
    func test_startOCRCaptureShowsFailureWhenRecognitionFails() {
        enum OCRTestError: Error {
            case failed
        }

        let permission = StubPermissionService(isAuthorized: true)
        let window = StubMainWindowController()
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            handler.didSelect(
                rect: CGRect(x: 10, y: 20, width: 300, height: 200),
                screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                displayID: CGMainDisplayID()
            )
        }

        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: window,
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            textRecognitionService: StubTextRecognitionService(result: .failure(OCRTestError.failed)),
            selectionOverlayController: overlay
        )

        coordinator.startOCRCapture()

        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline, coordinator.ocrDisplayText != "OCR识别失败" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        XCTAssertEqual(coordinator.ocrDisplayText, "OCR识别失败")
        XCTAssertEqual(coordinator.userMessage, "已保存: dummy.png")
    }

    @MainActor
    func test_invalidSelectionIsHandledAsCancel() {
        let permission = StubPermissionService(isAuthorized: true)
        let window = StubMainWindowController()
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            // 发送一个极小/无效的选区 (1pt 宽)
            handler.didSelect(
                rect: CGRect(x: 10, y: 20, width: 1, height: 100),
                screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                displayID: CGMainDisplayID()
            )
        }
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: window,
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            selectionOverlayController: overlay
        )

        coordinator.startCapture()

        // 无效选区按取消处理
        XCTAssertEqual(overlay.dismissCallCount, 1)
        XCTAssertTrue(window.showCalled)
        XCTAssertEqual(coordinator.state, .ready)
    }

    @MainActor
    func test_repeatedTerminalEventsAreIgnoredByCoordinatorSession() {
        let permission = StubPermissionService(isAuthorized: true)
        let window = StubMainWindowController()
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            // 先调用取消，再调用选中
            handler.didCancelSelection()
            handler.didSelect(
                rect: CGRect(x: 10, y: 20, width: 100, height: 100),
                screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                displayID: CGMainDisplayID()
            )
        }
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: window,
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            selectionOverlayController: overlay
        )

        coordinator.startCapture()

        // 只有第一个终态被处理，第二个被忽略
        XCTAssertEqual(overlay.dismissCallCount, 1)
        XCTAssertTrue(window.showCalled)
        XCTAssertEqual(coordinator.state, .ready)
    }

    @MainActor
    func test_startTranslationShowsHintWhenNoRecognizedText() {
        let permission = StubPermissionService(isAuthorized: true)
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: StubMainWindowController(),
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            selectionOverlayController: StubOverlayController()
        )

        coordinator.startTranslation()

        XCTAssertEqual(coordinator.translationDisplayText, "暂无可翻译内容，请先执行 OCR")
    }

    @MainActor
    func test_startTranslationShowsConfigHintWhenLoadConfigFails() {
        enum LoadError: Error {
            case failed
        }

        let permission = StubPermissionService(isAuthorized: true)
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            handler.didSelect(
                rect: CGRect(x: 10, y: 20, width: 300, height: 200),
                screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                displayID: CGMainDisplayID()
            )
        }

        let configStore = StubLLMConfigStore(loadResult: .failure(LoadError.failed))
        let translationService = StubLLMTranslationService(result: .success("翻译结果"))
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: StubMainWindowController(),
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            textRecognitionService: StubTextRecognitionService(result: .success("待翻译文本")),
            llmConfigStore: configStore,
            llmTranslationService: translationService,
            selectionOverlayController: overlay
        )

        coordinator.startOCRCapture()

        let ocrDeadline = Date().addingTimeInterval(1)
        while Date() < ocrDeadline, coordinator.ocrDisplayText != "待翻译文本" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        coordinator.startTranslation()

        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline, coordinator.translationDisplayText == "翻译中" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        XCTAssertEqual(coordinator.translationDisplayText, "读取配置失败，请先在设置中保存")
        XCTAssertEqual(translationService.callCount, 0)
    }

    @MainActor
    func test_startTranslationShowsConfigHintWhenValidationFails() {
        let permission = StubPermissionService(isAuthorized: true)
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            handler.didSelect(
                rect: CGRect(x: 10, y: 20, width: 300, height: 200),
                screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                displayID: CGMainDisplayID()
            )
        }

        let invalidConfig = LLMConfig(providerType: .cloudLLM, apiBaseURL: "invalid", apiKey: "", modelID: "")
        let configStore = StubLLMConfigStore(loadResult: .success(invalidConfig))
        let translationService = StubLLMTranslationService(result: .success("翻译结果"))
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: StubMainWindowController(),
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            textRecognitionService: StubTextRecognitionService(result: .success("待翻译文本")),
            llmConfigStore: configStore,
            llmTranslationService: translationService,
            selectionOverlayController: overlay
        )

        coordinator.startOCRCapture()

        let ocrDeadline = Date().addingTimeInterval(1)
        while Date() < ocrDeadline, coordinator.ocrDisplayText != "待翻译文本" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        coordinator.startTranslation()

        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline, coordinator.translationDisplayText == "翻译中" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        XCTAssertEqual(coordinator.translationDisplayText, "请先在设置中保存有效的 API 配置")
        XCTAssertEqual(translationService.callCount, 0)
    }

    @MainActor
    func test_startTranslationShowsProgressAndResult() {
        let permission = StubPermissionService(isAuthorized: true)
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            handler.didSelect(
                rect: CGRect(x: 10, y: 20, width: 300, height: 200),
                screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                displayID: CGMainDisplayID()
            )
        }

        let config = LLMConfig(providerType: .cloudLLM, apiBaseURL: "https://api.example.com/v1", apiKey: "key", modelID: "model")
        let configStore = StubLLMConfigStore(loadResult: .success(config))
        let translationService = StubLLMTranslationService(result: .success("translated"), delayNanoseconds: 200_000_000)
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: StubMainWindowController(),
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            textRecognitionService: StubTextRecognitionService(result: .success("待翻译文本")),
            llmConfigStore: configStore,
            llmTranslationService: translationService,
            selectionOverlayController: overlay
        )

        coordinator.startOCRCapture()

        let ocrDeadline = Date().addingTimeInterval(1)
        while Date() < ocrDeadline, coordinator.ocrDisplayText != "待翻译文本" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        coordinator.startTranslation()

        let progressDeadline = Date().addingTimeInterval(1)
        while Date() < progressDeadline, coordinator.translationDisplayText != "翻译中" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        XCTAssertEqual(coordinator.translationDisplayText, "翻译中")

        let resultDeadline = Date().addingTimeInterval(1)
        while Date() < resultDeadline, coordinator.translationDisplayText != "translated" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        XCTAssertEqual(coordinator.translationDisplayText, "translated")
        XCTAssertEqual(translationService.callCount, 1)
        XCTAssertEqual(translationService.lastText, "待翻译文本")
        XCTAssertEqual(translationService.lastConfig, config)
    }

    @MainActor
    func test_startTranslationExtractsContentAfterThinkTag() {
        let permission = StubPermissionService(isAuthorized: true)
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            handler.didSelect(
                rect: CGRect(x: 10, y: 20, width: 300, height: 200),
                screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                displayID: CGMainDisplayID()
            )
        }

        let config = LLMConfig(providerType: .cloudLLM, apiBaseURL: "https://api.example.com/v1", apiKey: "key", modelID: "model")
        let configStore = StubLLMConfigStore(loadResult: .success(config))
        let translationService = StubLLMTranslationService(result: .success("<think>分析过程</think>\n最终翻译"))
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: StubMainWindowController(),
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            textRecognitionService: StubTextRecognitionService(result: .success("待翻译文本")),
            llmConfigStore: configStore,
            llmTranslationService: translationService,
            selectionOverlayController: overlay
        )

        coordinator.startOCRCapture()

        let ocrDeadline = Date().addingTimeInterval(1)
        while Date() < ocrDeadline, coordinator.ocrDisplayText != "待翻译文本" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        coordinator.startTranslation()

        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline, coordinator.translationDisplayText == "翻译中" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        XCTAssertEqual(coordinator.translationDisplayText, "最终翻译")
    }

    @MainActor
    func test_startTranslationShowsEmptyWhenOnlyThinkContent() {
        let permission = StubPermissionService(isAuthorized: true)
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            handler.didSelect(
                rect: CGRect(x: 10, y: 20, width: 300, height: 200),
                screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                displayID: CGMainDisplayID()
            )
        }

        let config = LLMConfig(providerType: .cloudLLM, apiBaseURL: "https://api.example.com/v1", apiKey: "key", modelID: "model")
        let configStore = StubLLMConfigStore(loadResult: .success(config))
        let translationService = StubLLMTranslationService(result: .success("<think>分析过程</think>"))
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: StubMainWindowController(),
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            textRecognitionService: StubTextRecognitionService(result: .success("待翻译文本")),
            llmConfigStore: configStore,
            llmTranslationService: translationService,
            selectionOverlayController: overlay
        )

        coordinator.startOCRCapture()

        let ocrDeadline = Date().addingTimeInterval(1)
        while Date() < ocrDeadline, coordinator.ocrDisplayText != "待翻译文本" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        coordinator.startTranslation()

        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline, coordinator.translationDisplayText == "翻译中" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        XCTAssertEqual(coordinator.translationDisplayText, "翻译结果为空")
    }

    @MainActor
    func test_startTranslationShowsFailureWhenServiceThrows() {
        enum TranslationError: Error {
            case failed
        }

        let permission = StubPermissionService(isAuthorized: true)
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            handler.didSelect(
                rect: CGRect(x: 10, y: 20, width: 300, height: 200),
                screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                displayID: CGMainDisplayID()
            )
        }

        let config = LLMConfig(providerType: .cloudLLM, apiBaseURL: "https://api.example.com/v1", apiKey: "key", modelID: "model")
        let configStore = StubLLMConfigStore(loadResult: .success(config))
        let translationService = StubLLMTranslationService(result: .failure(TranslationError.failed))
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: StubMainWindowController(),
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            textRecognitionService: StubTextRecognitionService(result: .success("待翻译文本")),
            llmConfigStore: configStore,
            llmTranslationService: translationService,
            selectionOverlayController: overlay
        )

        coordinator.startOCRCapture()

        let ocrDeadline = Date().addingTimeInterval(1)
        while Date() < ocrDeadline, coordinator.ocrDisplayText != "待翻译文本" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        coordinator.startTranslation()

        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline, coordinator.translationDisplayText == "翻译中" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        XCTAssertTrue(coordinator.translationDisplayText?.hasPrefix("翻译失败") ?? false)
    }

    @MainActor
    func test_startTranslationUsesLatestRecognizedText() {
        let permission = StubPermissionService(isAuthorized: true)
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            handler.didSelect(
                rect: CGRect(x: 10, y: 20, width: 300, height: 200),
                screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                displayID: CGMainDisplayID()
            )
        }

        let config = LLMConfig(providerType: .cloudLLM, apiBaseURL: "https://api.example.com/v1", apiKey: "key", modelID: "model")
        let configStore = StubLLMConfigStore(loadResult: .success(config))
        let translationService = StubLLMTranslationService(result: .success("translated"))
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: StubMainWindowController(),
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            textRecognitionService: StubTextRecognitionService(result: .success("  first pass  ")),
            llmConfigStore: configStore,
            llmTranslationService: translationService,
            selectionOverlayController: overlay
        )

        coordinator.startOCRCapture()

        let ocrDeadline = Date().addingTimeInterval(1)
        while Date() < ocrDeadline, coordinator.ocrDisplayText != "first pass" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        coordinator.startTranslation()

        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline, coordinator.translationDisplayText == "翻译中" {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        XCTAssertEqual(translationService.lastText, "first pass")
    }

    @MainActor
    func test_startColorPickPresentsColorPickOverlayMode() {
        let permission = StubPermissionService(isAuthorized: true)
        let window = StubMainWindowController()
        let overlay = StubOverlayController()
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: window,
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            selectionOverlayController: overlay
        )

        coordinator.startColorPick()

        XCTAssertTrue(window.hideCalled)
        XCTAssertEqual(overlay.presentCallCount, 1)
        XCTAssertEqual(overlay.lastMode, .colorPick)
        XCTAssertEqual(coordinator.state, .selecting)
    }

    @MainActor
    func test_startColorPickUsesSinglePixelAndCopiesHexText() {
        let permission = StubPermissionService(isAuthorized: true)
        let window = StubMainWindowController()
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            handler.didSelect(
                rect: CGRect(x: 50, y: 50, width: 1, height: 1),
                screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                displayID: CGMainDisplayID()
            )
        }

        let clipboard = RecordingClipboardService()
        clipboard.textCopyResult = true
        let image = makeSinglePixelImage(r: 0xA1, g: 0xB2, b: 0xC3)
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: window,
            screenCaptureService: StubSinglePixelScreenCaptureService(image: image),
            imageExportService: DummyImageExportService(),
            clipboardService: clipboard,
            selectionOverlayController: overlay
        )

        coordinator.startColorPick()

        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline, coordinator.userMessage == nil {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        XCTAssertEqual(coordinator.colorDisplayText, "#A1B2C3")
        XCTAssertEqual(clipboard.copiedTexts, ["#A1B2C3"])
        XCTAssertTrue(clipboard.copiedImages.isEmpty)
        XCTAssertEqual(coordinator.userMessage, "取色成功: #A1B2C3（已复制）")
        XCTAssertEqual(overlay.dismissCallCount, 1)
        XCTAssertTrue(window.showCalled)
        XCTAssertEqual(coordinator.state, .ready)
    }

    @MainActor
    func test_startColorPickShowsCopyFailureMessageWhenTextCopyFails() {
        let permission = StubPermissionService(isAuthorized: true)
        let window = StubMainWindowController()
        let overlay = StubOverlayController()
        overlay.onPresent = { handler in
            handler.didSelect(
                rect: CGRect(x: 50, y: 50, width: 1, height: 1),
                screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                displayID: CGMainDisplayID()
            )
        }

        let clipboard = RecordingClipboardService()
        clipboard.textCopyResult = false
        let image = makeSinglePixelImage(r: 0x11, g: 0x22, b: 0x33)
        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: window,
            screenCaptureService: StubSinglePixelScreenCaptureService(image: image),
            imageExportService: DummyImageExportService(),
            clipboardService: clipboard,
            selectionOverlayController: overlay
        )

        coordinator.startColorPick()

        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline, coordinator.userMessage == nil {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        XCTAssertEqual(coordinator.colorDisplayText, "#112233")
        XCTAssertEqual(clipboard.copiedTexts, ["#112233"])
        XCTAssertEqual(coordinator.userMessage, "取色成功: #112233（复制失败）")
        XCTAssertEqual(overlay.dismissCallCount, 1)
        XCTAssertTrue(window.showCalled)
        XCTAssertEqual(coordinator.state, .ready)
    }

    @MainActor
    func test_overlayFailureRestoresMainWindowAndSetsUserMessage() {
        // 验证 overlay 创建失败时恢复主窗口并设置错误消息
        let permission = StubPermissionService(isAuthorized: true)
        let window = StubMainWindowController()
        let overlay = StubOverlayController()
        struct TestError: Error {}
        overlay.presentError = TestError()

        let coordinator = CaptureCoordinator(
            permissionService: permission,
            mainWindowController: window,
            screenCaptureService: DummyScreenCaptureService(),
            imageExportService: DummyImageExportService(),
            clipboardService: DummyClipboardService(),
            selectionOverlayController: overlay
        )

        coordinator.startCapture()

        XCTAssertTrue(window.hideCalled)
        XCTAssertTrue(window.showCalled)
        XCTAssertEqual(overlay.presentCallCount, 1)
        XCTAssertEqual(overlay.dismissCallCount, 0)
        XCTAssertEqual(coordinator.state, .ready)
        XCTAssertEqual(coordinator.userMessage, "无法进入截图模式，请重试")
    }
}