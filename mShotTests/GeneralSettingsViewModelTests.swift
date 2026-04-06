import XCTest
import Security
@testable import mShot

private final class StubHotkeySettingsStore: HotkeySettingsStore {
    var loadedSettings: HotkeySettings = .init(capture: nil, ocr: nil, colorPick: nil)
    var savedSettings: HotkeySettings?
    var loadError: Error?
    var saveError: Error?

    func loadHotkeySettings() throws -> HotkeySettings {
        if let loadError {
            throw loadError
        }
        return loadedSettings
    }

    func saveHotkeySettings(_ settings: HotkeySettings) throws {
        if let saveError {
            throw saveError
        }
        savedSettings = settings
    }

    nonisolated deinit {}
}

@MainActor
private final class StubGlobalHotkeyService: GlobalHotkeyApplying {
    var applyCallCount = 0
    var shouldThrow = false
    var lastCapture: HotkeyBinding?
    var lastOCR: HotkeyBinding?
    var lastColorPick: HotkeyBinding?

    func apply(
        capture: HotkeyBinding?,
        ocr: HotkeyBinding?,
        colorPick: HotkeyBinding?,
        onCapture: @escaping HotkeyAction,
        onOCR: @escaping HotkeyAction,
        onColorPick: @escaping HotkeyAction
    ) throws {
        applyCallCount += 1
        lastCapture = capture
        lastOCR = ocr
        lastColorPick = colorPick

        if shouldThrow {
            throw GlobalHotkeyError.registerFailed(-7777)
        }
    }

    nonisolated deinit {}
}

final class GeneralSettingsViewModelTests: XCTestCase {
    @MainActor
    func test_loadCopiesStoredBindings() {
        let store = StubHotkeySettingsStore()
        store.loadedSettings = .init(
            capture: HotkeyBinding(keyCode: 20, modifiers: 1_179_648),
            ocr: HotkeyBinding(keyCode: 31, modifiers: 1_179_648),
            colorPick: HotkeyBinding(keyCode: 35, modifiers: 1_179_648)
        )
        let service = StubGlobalHotkeyService()
        let viewModel = GeneralSettingsViewModel(store: store, hotkeyService: service)

        viewModel.load()

        XCTAssertEqual(viewModel.captureBinding, HotkeyBinding(keyCode: 20, modifiers: 1_179_648))
        XCTAssertEqual(viewModel.ocrBinding, HotkeyBinding(keyCode: 31, modifiers: 1_179_648))
        XCTAssertEqual(viewModel.colorPickBinding, HotkeyBinding(keyCode: 35, modifiers: 1_179_648))
        XCTAssertNil(viewModel.statusMessage)
    }

    @MainActor
    func test_saveRejectsConflictBindings() {
        let store = StubHotkeySettingsStore()
        let service = StubGlobalHotkeyService()
        let viewModel = GeneralSettingsViewModel(store: store, hotkeyService: service)
        let same = HotkeyBinding(keyCode: 20, modifiers: 1_179_648)

        viewModel.captureBinding = same
        viewModel.ocrBinding = same

        XCTAssertFalse(viewModel.save())
        XCTAssertEqual(viewModel.statusMessage, "快捷键冲突，请设置不同组合键")
        XCTAssertEqual(service.applyCallCount, 0)
        XCTAssertNil(store.savedSettings)
    }

    @MainActor
    func test_saveRejectsConflictBetweenCaptureAndColorPick() {
        let store = StubHotkeySettingsStore()
        let service = StubGlobalHotkeyService()
        let viewModel = GeneralSettingsViewModel(store: store, hotkeyService: service)
        let same = HotkeyBinding(keyCode: 20, modifiers: 1_179_648)

        viewModel.captureBinding = same
        viewModel.colorPickBinding = same

        XCTAssertFalse(viewModel.save())
        XCTAssertEqual(viewModel.statusMessage, "快捷键冲突，请设置不同组合键")
        XCTAssertEqual(service.applyCallCount, 0)
        XCTAssertNil(store.savedSettings)
    }
    @MainActor
    func test_saveRejectsConflictBetweenOCRAndColorPick() {
        let store = StubHotkeySettingsStore()
        let service = StubGlobalHotkeyService()
        let viewModel = GeneralSettingsViewModel(store: store, hotkeyService: service)
        let same = HotkeyBinding(keyCode: 31, modifiers: 1_179_648)

        viewModel.ocrBinding = same
        viewModel.colorPickBinding = same

        XCTAssertFalse(viewModel.save())
        XCTAssertEqual(viewModel.statusMessage, "快捷键冲突，请设置不同组合键")
        XCTAssertEqual(service.applyCallCount, 0)
        XCTAssertNil(store.savedSettings)
    }
    @MainActor
    func test_savePersistsThenAppliesHotkeys() {
        let store = StubHotkeySettingsStore()
        let service = StubGlobalHotkeyService()
        let viewModel = GeneralSettingsViewModel(store: store, hotkeyService: service)

        let capture = HotkeyBinding(keyCode: 20, modifiers: 1_179_648)
        let colorPick = HotkeyBinding(keyCode: 35, modifiers: 1_179_648)
        viewModel.captureBinding = capture
        viewModel.ocrBinding = nil
        viewModel.colorPickBinding = colorPick

        XCTAssertTrue(viewModel.save())
        XCTAssertEqual(store.savedSettings, HotkeySettings(capture: capture, ocr: nil, colorPick: colorPick))
        XCTAssertEqual(service.applyCallCount, 1)
        XCTAssertEqual(service.lastCapture, capture)
        XCTAssertNil(service.lastOCR)
        XCTAssertEqual(service.lastColorPick, colorPick)
        XCTAssertEqual(viewModel.statusMessage, "保存成功")
    }


    @MainActor
    func test_saveShowsRegistrationFailureAfterPersistSuccess() {
        let store = StubHotkeySettingsStore()
        let service = StubGlobalHotkeyService()
        service.shouldThrow = true
        let viewModel = GeneralSettingsViewModel(store: store, hotkeyService: service)

        viewModel.captureBinding = HotkeyBinding(keyCode: 20, modifiers: 1_179_648)

        XCTAssertFalse(viewModel.save())
        XCTAssertNotNil(store.savedSettings)
        XCTAssertEqual(service.applyCallCount, 1)
        XCTAssertEqual(viewModel.statusMessage, "快捷键注册失败，请更换组合键")
    }

    @MainActor
    func test_saveShowsFailureWhenStoreThrows() {
        let store = StubHotkeySettingsStore()
        store.saveError = LLMConfigStoreError.keychainStatus(errSecAuthFailed)
        let service = StubGlobalHotkeyService()
        let viewModel = GeneralSettingsViewModel(store: store, hotkeyService: service)

        viewModel.captureBinding = HotkeyBinding(keyCode: 20, modifiers: 1_179_648)

        XCTAssertFalse(viewModel.save())
        XCTAssertEqual(viewModel.statusMessage, "保存失败")
        XCTAssertEqual(service.applyCallCount, 0)
    }
}
