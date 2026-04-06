import CoreGraphics
import AppKit
import Combine
import Foundation

protocol MainWindowControlling {
    func hideMainWindow()
    func showMainWindow()
}

struct DefaultMainWindowController: MainWindowControlling {
    func hideMainWindow() {}
    func showMainWindow() {}
}

final class MinimalDeinitProbe {
    nonisolated deinit {}
}

@MainActor
final class CaptureCoordinator: ObservableObject, SelectionOverlaySessionHandler {
    enum State: Equatable {
        case idle
        case ready
        case permissionDenied
        case needsRestartToApplyPermission
        case selecting
    }

    private enum CaptureIntent {
        case normal
        case ocr
        case color
    }

    private let permissionService: PermissionService
    private let mainWindowController: MainWindowControlling
    private let screenCaptureService: ScreenCaptureService
    private let imageExportService: ImageExportService
    private let clipboardService: ClipboardService
    private let textRecognitionService: TextRecognitionService
    private let llmConfigStore: LLMConfigStore
    private let llmTranslationService: LLMTranslationService
    private let selectionOverlayController: SelectionOverlayControlling
    private var hasRequestedPermissionOnLaunch = false
    private var hasRequestedPermissionInCurrentProcess = false
    private var pendingCaptureIntent: CaptureIntent = .normal
    private var latestRecognizedText: String?
    private var translationTask: Task<Void, Never>?

    @Published private(set) var state: State = .idle
    @Published private(set) var userMessage: String?
    @Published private(set) var ocrDisplayText: String?
    @Published private(set) var translationDisplayText: String?
    @Published private(set) var colorDisplayText: String?

    init(
        permissionService: PermissionService,
        mainWindowController: MainWindowControlling,
        screenCaptureService: ScreenCaptureService,
        imageExportService: ImageExportService,
        clipboardService: ClipboardService,
        textRecognitionService: TextRecognitionService = DefaultVisionTextRecognitionService(),
        llmConfigStore: LLMConfigStore = KeychainLLMConfigStore(service: "com.yz.mShot.llm.config"),
        llmTranslationService: LLMTranslationService = DefaultLLMTranslationService(),
        selectionOverlayController: SelectionOverlayControlling
    ) {
        self.permissionService = permissionService
        self.mainWindowController = mainWindowController
        self.screenCaptureService = screenCaptureService
        self.imageExportService = imageExportService
        self.clipboardService = clipboardService
        self.textRecognitionService = textRecognitionService
        self.llmConfigStore = llmConfigStore
        self.llmTranslationService = llmTranslationService
        self.selectionOverlayController = selectionOverlayController
    }

    nonisolated deinit {}

    func prepareOnLaunch() {
        if permissionService.isScreenCaptureAuthorized() {
            state = .ready
            return
        }

        guard !hasRequestedPermissionOnLaunch else {
            state = .permissionDenied
            return
        }

        hasRequestedPermissionOnLaunch = true
        hasRequestedPermissionInCurrentProcess = true

        if permissionService.requestScreenCaptureAccess() {
            state = .ready
        } else {
            state = .permissionDenied
        }
    }

    func refreshPermissionStatus() {
        if permissionService.isScreenCaptureAuthorized() {
            state = state == .permissionDenied && hasRequestedPermissionInCurrentProcess
            ? .needsRestartToApplyPermission
            : .ready
        } else {
            state = .permissionDenied
        }
    }

    func startCapture() {
        pendingCaptureIntent = .normal
        startCaptureWithCurrentIntent()
    }

    func startOCRCapture() {
        pendingCaptureIntent = .ocr
        ocrDisplayText = nil
        translationDisplayText = nil
        colorDisplayText = nil
        latestRecognizedText = nil
        startCaptureWithCurrentIntent()
    }

    func startColorPick() {
        pendingCaptureIntent = .color
        userMessage = nil
        ocrDisplayText = nil
        translationDisplayText = nil
        latestRecognizedText = nil
        startCaptureWithCurrentIntent()
    }

    func startTranslation() {
        let sourceText = latestRecognizedText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !sourceText.isEmpty else {
            translationDisplayText = "暂无可翻译内容，请先执行 OCR"
            return
        }

        translationTask?.cancel()
        translationDisplayText = "翻译中"

        translationTask = Task {
            let config: LLMConfig
            do {
                config = try llmConfigStore.loadConfig()
            } catch {
                await MainActor.run {
                    translationDisplayText = "读取配置失败，请先在设置中保存"
                }
                return
            }

            let validationError = LLMConfigValidator().validate(config)
            if validationError != nil {
                await MainActor.run {
                    translationDisplayText = "请先在设置中保存有效的 API 配置"
                }
                return
            }

            do {
                let translatedText = try await llmTranslationService.translate(text: sourceText, config: config)
                let visibleText = extractVisibleTranslationText(from: translatedText)
                await MainActor.run {
                    translationDisplayText = visibleText.isEmpty ? "翻译结果为空" : visibleText
                }
            } catch is CancellationError {
            } catch {
                await MainActor.run {
                    translationDisplayText = "翻译失败: \(error.localizedDescription)"
                }
            }
        }
    }

    private func extractVisibleTranslationText(from rawText: String) -> String {
        let trimmedText = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let thinkEndRange = trimmedText.range(of: "</think>", options: .backwards) else {
            return trimmedText
        }

        return String(trimmedText[thinkEndRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func startCaptureWithCurrentIntent() {
        guard state != .needsRestartToApplyPermission else {
            return
        }

        if permissionService.isScreenCaptureAuthorized() {
            userMessage = nil
            mainWindowController.hideMainWindow()
            state = .selecting

            do {
                let mode: SelectionOverlayMode = pendingCaptureIntent == .color ? .colorPick : .region
                try selectionOverlayController.presentOverlay(handler: self, mode: mode)
            } catch {
                mainWindowController.showMainWindow()
                state = .ready
                userMessage = "无法进入截图模式，请重试"
            }
            return
        }

        let granted = permissionService.requestScreenCaptureAccess()
        if granted {
            state = .needsRestartToApplyPermission
            userMessage = "权限已开启，请重启应用以生效"
        } else {
            state = .permissionDenied
            userMessage = "需要开启屏幕录制权限后才能截图"
        }
    }

    func didSelect(rect: CGRect, screenFrame: CGRect, displayID: CGDirectDisplayID) {
        guard state == .selecting else { return }

        let captureIntent = pendingCaptureIntent

        let minimumSize: CGFloat = captureIntent == .color ? 1 : 2
        guard rect.width >= minimumSize, rect.height >= minimumSize else {
            didCancelSelection()
            return
        }

        pendingCaptureIntent = .normal

        Task {
            do {
                NSLog("[DevDebug] 截图协调: 开始截图，rect: \(rect), screenFrame: \(screenFrame), displayID: \(displayID)")

                let cgImage = try screenCaptureService.capture(
                    rect: rect,
                    on: displayID,
                    screenFrame: screenFrame
                )
                NSLog("[DevDebug] 截图协调: 截图成功")

                if captureIntent == .color {
                    await MainActor.run {
                        finishSelectionFlow()

                        guard let hex = self.hexColorString(from: cgImage) else {
                            self.userMessage = "取色失败: 无法解析像素颜色"
                            return
                        }

                        self.colorDisplayText = hex
                        let copiedText = self.clipboardService.copyText(hex)
                        if copiedText {
                            self.userMessage = "取色成功: \(hex)（已复制）"
                        } else {
                            self.userMessage = "取色成功: \(hex)（复制失败）"
                        }
                    }
                    return
                }

                NSLog("[DevDebug] 截图协调: 开始保存，调用 imageExportService.save()")
                let fileURL = try imageExportService.save(cgImage: cgImage, to: nil, filename: nil)
                NSLog("[DevDebug] 截图协调: 保存成功: \(fileURL)")

                let nsImage = NSImage(cgImage: cgImage, size: NSSize.zero)
                let copied = clipboardService.copy(nsImage)
                NSLog("[DevDebug] 截图协调: 复制到剪贴板: \(copied)")

                await MainActor.run {
                    finishSelectionFlow()

                    if copied {
                        userMessage = "已保存: \(fileURL.lastPathComponent)"
                    } else {
                        userMessage = "已保存，但无法复制到剪贴板"
                    }
                }

                guard captureIntent == .ocr else {
                    return
                }

                await MainActor.run {
                    ocrDisplayText = "OCR识别中"
                    latestRecognizedText = nil
                    translationDisplayText = nil
                }

                do {
                    let recognizedText = try await textRecognitionService.recognizeText(in: cgImage)
                    let trimmedText = recognizedText.trimmingCharacters(in: .whitespacesAndNewlines)
                    await MainActor.run {
                        if trimmedText.isEmpty {
                            ocrDisplayText = "未识别到文字"
                            latestRecognizedText = nil
                        } else {
                            ocrDisplayText = trimmedText
                            latestRecognizedText = trimmedText
                        }
                    }
                } catch {
                    await MainActor.run {
                        ocrDisplayText = "OCR识别失败"
                        latestRecognizedText = nil
                    }
                }
            } catch {
                NSLog("[DevDebug] 截图协调: 错误: \(error)")
                await MainActor.run {
                    finishSelectionFlow()
                    userMessage = "截图失败: \(error.localizedDescription)"
                }
            }
        }
    }

    func didCancelSelection() {
        guard state == .selecting else { return }

        pendingCaptureIntent = .normal
        finishSelectionFlow()
    }

    private func finishSelectionFlow() {
        selectionOverlayController.dismissOverlay()
        mainWindowController.showMainWindow()
        state = .ready
    }

    private func hexColorString(from image: CGImage) -> String? {
        guard let dataProvider = image.dataProvider,
              let data = dataProvider.data else {
            return nil
        }

        let ptr = CFDataGetBytePtr(data)
        let length = CFDataGetLength(data)
        guard let ptr, length >= 4 else {
            return nil
        }

        let bitmapInfo = image.bitmapInfo.rawValue
        let alphaInfo = CGImageAlphaInfo(rawValue: bitmapInfo & CGBitmapInfo.alphaInfoMask.rawValue) ?? .none
        let byteOrder = CGBitmapInfo(rawValue: bitmapInfo & CGBitmapInfo.byteOrderMask.rawValue)

        let bytesPerPixel = max(1, image.bitsPerPixel / 8)
        guard length >= bytesPerPixel else {
            return nil
        }

        let pixel = UnsafeBufferPointer(start: ptr, count: bytesPerPixel)

        let r: UInt8
        let g: UInt8
        let b: UInt8

        switch (alphaInfo, byteOrder) {
        case (.premultipliedFirst, .byteOrder32Little),
             (.first, .byteOrder32Little),
             (.noneSkipFirst, .byteOrder32Little):
            b = pixel[1]
            g = pixel[2]
            r = pixel[3]
        case (.premultipliedLast, .byteOrder32Big),
             (.last, .byteOrder32Big),
             (.noneSkipLast, .byteOrder32Big):
            r = pixel[0]
            g = pixel[1]
            b = pixel[2]
        default:
            // fallback for common RGBA layout used by test stubs
            r = pixel[0]
            g = pixel[min(1, bytesPerPixel - 1)]
            b = pixel[min(2, bytesPerPixel - 1)]
        }

        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
