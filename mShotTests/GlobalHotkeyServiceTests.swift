import XCTest
@testable import mShot

final class GlobalHotkeyServiceTests: XCTestCase {
    @MainActor
    func test_applyRegistersAllConfiguredHotkeys() throws {
        let registrar = StubGlobalHotkeyRegistrar()
        let service = GlobalHotkeyService(registrar: registrar)

        try service.apply(
            capture: HotkeyBinding(keyCode: 20, modifiers: 1_179_648),
            ocr: HotkeyBinding(keyCode: 31, modifiers: 1_179_648),
            colorPick: HotkeyBinding(keyCode: 35, modifiers: 1_179_648),
            onCapture: {},
            onOCR: {},
            onColorPick: {}
        )

        XCTAssertEqual(registrar.registeredIDs.sorted(), [1, 2, 3])
        XCTAssertEqual(registrar.activeIDs, [1, 2, 3])
    }

    @MainActor
    func test_applyUnregistersOldBeforeRegisteringNew() throws {
        let registrar = StubGlobalHotkeyRegistrar()
        let service = GlobalHotkeyService(registrar: registrar)

        try service.apply(
            capture: HotkeyBinding(keyCode: 20, modifiers: 1_179_648),
            ocr: nil,
            colorPick: nil,
            onCapture: {},
            onOCR: {},
            onColorPick: {}
        )

        try service.apply(
            capture: nil,
            ocr: nil,
            colorPick: nil,
            onCapture: {},
            onOCR: {},
            onColorPick: {}
        )

        XCTAssertGreaterThanOrEqual(registrar.unregisterAllCallCount, 2)
        XCTAssertTrue(registrar.activeIDs.isEmpty)
    }

    @MainActor
    func test_routeCaptureOCRAndColorPickActions() throws {
        let registrar = StubGlobalHotkeyRegistrar()
        let service = GlobalHotkeyService(registrar: registrar)
        var captureCount = 0
        var ocrCount = 0
        var colorPickCount = 0

        try service.apply(
            capture: HotkeyBinding(keyCode: 20, modifiers: 1_179_648),
            ocr: HotkeyBinding(keyCode: 31, modifiers: 1_179_648),
            colorPick: HotkeyBinding(keyCode: 35, modifiers: 1_179_648),
            onCapture: { captureCount += 1 },
            onOCR: { ocrCount += 1 },
            onColorPick: { colorPickCount += 1 }
        )

        registrar.trigger(id: 1)
        registrar.trigger(id: 2)
        registrar.trigger(id: 3)

        XCTAssertEqual(captureCount, 1)
        XCTAssertEqual(ocrCount, 1)
        XCTAssertEqual(colorPickCount, 1)
    }

    @MainActor
    func test_applyUnregistersAllWhenColorPickRegistrationFails() {
        let registrar = StubGlobalHotkeyRegistrar()
        registrar.failingIDs = [3]
        let service = GlobalHotkeyService(registrar: registrar)

        XCTAssertThrowsError(
            try service.apply(
                capture: HotkeyBinding(keyCode: 20, modifiers: 1_179_648),
                ocr: HotkeyBinding(keyCode: 31, modifiers: 1_179_648),
                colorPick: HotkeyBinding(keyCode: 35, modifiers: 1_179_648),
                onCapture: {},
                onOCR: {},
                onColorPick: {}
            )
        ) { error in
            XCTAssertEqual(error as? GlobalHotkeyError, .registerFailed(-7777))
        }

        XCTAssertEqual(registrar.unregisterAllCallCount, 2)
        XCTAssertTrue(registrar.activeIDs.isEmpty)
    }
}

private final class StubGlobalHotkeyRegistrar: GlobalHotkeyRegistering {
    private(set) var registeredIDs: [UInt32] = []
    private(set) var unregisterAllCallCount = 0
    private(set) var activeIDs: Set<UInt32> = []
    var failingIDs: Set<UInt32> = []

    private var actions: [UInt32: HotkeyAction] = [:]

    func unregisterAll() {
        unregisterAllCallCount += 1
        activeIDs.removeAll()
        actions.removeAll()
    }

    func register(id: UInt32, binding: HotkeyBinding, action: @escaping HotkeyAction) throws {
        if failingIDs.contains(id) {
            throw GlobalHotkeyError.registerFailed(-7777)
        }

        registeredIDs.append(id)
        activeIDs.insert(id)
        actions[id] = action
    }

    @MainActor
    func trigger(id: UInt32) {
        actions[id]?()
    }

    nonisolated deinit {}
}
