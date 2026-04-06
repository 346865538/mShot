import Foundation
import AppKit
import Carbon

enum GlobalHotkeyError: Error, Equatable {
    case registerFailed(OSStatus)
}

typealias HotkeyAction = @MainActor () -> Void

protocol GlobalHotkeyRegistering {
    func unregisterAll()
    func register(id: UInt32, binding: HotkeyBinding, action: @escaping HotkeyAction) throws
}

@MainActor
protocol GlobalHotkeyApplying {
    func apply(
        capture: HotkeyBinding?,
        ocr: HotkeyBinding?,
        colorPick: HotkeyBinding?,
        onCapture: @escaping HotkeyAction,
        onOCR: @escaping HotkeyAction,
        onColorPick: @escaping HotkeyAction
    ) throws
}

@MainActor
final class GlobalHotkeyService: GlobalHotkeyApplying {
    private let registrar: GlobalHotkeyRegistering

    init(registrar: GlobalHotkeyRegistering = CarbonGlobalHotkeyRegistrar()) {
        self.registrar = registrar
    }

    nonisolated deinit {}

    func apply(
        capture: HotkeyBinding?,
        ocr: HotkeyBinding?,
        colorPick: HotkeyBinding?,
        onCapture: @escaping HotkeyAction,
        onOCR: @escaping HotkeyAction,
        onColorPick: @escaping HotkeyAction
    ) throws {
        registrar.unregisterAll()

        do {
            if let capture {
                try registrar.register(id: 1, binding: capture, action: onCapture)
            }
            if let ocr {
                try registrar.register(id: 2, binding: ocr, action: onOCR)
            }
            if let colorPick {
                try registrar.register(id: 3, binding: colorPick, action: onColorPick)
            }
        } catch {
            registrar.unregisterAll()
            throw error
        }
    }
}

final class CarbonGlobalHotkeyRegistrar: GlobalHotkeyRegistering {
    private static let hotkeySignature: OSType = 0x535A544B // SZTK
    private static let eventHandler: EventHandlerUPP = { _, event, userData in
        guard let event, let userData else {
            return noErr
        }

        let registrar = Unmanaged<CarbonGlobalHotkeyRegistrar>.fromOpaque(userData).takeUnretainedValue()
        return registrar.handle(event: event)
    }

    private var eventHandlerRef: EventHandlerRef?
    private var hotkeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var actions: [UInt32: HotkeyAction] = [:]

    deinit {
        unregisterAll()

        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
    }

    func unregisterAll() {
        for ref in hotkeyRefs.values {
            UnregisterEventHotKey(ref)
        }
        hotkeyRefs.removeAll()
        actions.removeAll()
    }

    func register(id: UInt32, binding: HotkeyBinding, action: @escaping HotkeyAction) throws {
        try installEventHandlerIfNeeded()

        var hotKeyRef: EventHotKeyRef?
        var hotkeyID = EventHotKeyID(signature: Self.hotkeySignature, id: id)

        let status = RegisterEventHotKey(
            UInt32(binding.keyCode),
            carbonModifiers(from: binding.modifiers),
            hotkeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )

        guard status == noErr, let hotKeyRef else {
            throw GlobalHotkeyError.registerFailed(status)
        }

        hotkeyRefs[id] = hotKeyRef
        actions[id] = action
    }

    private func installEventHandlerIfNeeded() throws {
        guard eventHandlerRef == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            Self.eventHandler,
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandlerRef
        )

        guard status == noErr else {
            throw GlobalHotkeyError.registerFailed(status)
        }
    }

    private func carbonModifiers(from cocoaModifiers: UInt) -> UInt32 {
        let flags = NSEvent.ModifierFlags(rawValue: cocoaModifiers)
        var carbonModifiers: UInt32 = 0

        if flags.contains(.command) {
            carbonModifiers |= UInt32(cmdKey)
        }
        if flags.contains(.option) {
            carbonModifiers |= UInt32(optionKey)
        }
        if flags.contains(.control) {
            carbonModifiers |= UInt32(controlKey)
        }
        if flags.contains(.shift) {
            carbonModifiers |= UInt32(shiftKey)
        }

        return carbonModifiers
    }

    private func handle(event: EventRef) -> OSStatus {
        var hotkeyID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotkeyID
        )

        guard status == noErr else {
            return status
        }

        guard let action = actions[hotkeyID.id] else {
            return noErr
        }

        Task { @MainActor in
            action()
        }

        return noErr
    }
}
