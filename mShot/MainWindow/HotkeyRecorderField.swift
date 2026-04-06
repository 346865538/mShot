import SwiftUI
import AppKit
import Carbon

struct HotkeyRecorderField: NSViewRepresentable {
    @Binding var binding: HotkeyBinding?

    func makeNSView(context: Context) -> KeyCaptureField {
        let field = KeyCaptureField()
        configure(field)
        return field
    }

    func updateNSView(_ nsView: KeyCaptureField, context: Context) {
        configure(nsView)
    }

    private func configure(_ field: KeyCaptureField) {
        field.onRecord = { keyCode, modifiers in
            binding = HotkeyBinding(keyCode: keyCode, modifiers: modifiers)
        }
        field.displayFormatter = { keyCode, modifiers in
            let binding = HotkeyBinding(keyCode: keyCode, modifiers: modifiers)
            return Self.recordedDisplayText(for: binding)
        }
        field.apply(binding: binding)
    }

    private static func recordedDisplayText(for binding: HotkeyBinding) -> String {
        let flags = NSEvent.ModifierFlags(rawValue: binding.modifiers)
        var symbols = ""

        if flags.contains(.control) { symbols += "⌃" }
        if flags.contains(.option) { symbols += "⌥" }
        if flags.contains(.shift) { symbols += "⇧" }
        if flags.contains(.command) { symbols += "⌘" }

        let key = keyName(for: binding.keyCode)
        return symbols + key
    }

    private static func keyName(for keyCode: UInt16) -> String {
        if let layout = currentKeyboardLayout() {
            var deadKeyState: UInt32 = 0
            let maxLength: Int = 4
            var actualLength = 0
            var chars = [UniChar](repeating: 0, count: maxLength)

            let status = UCKeyTranslate(
                layout,
                keyCode,
                UInt16(kUCKeyActionDisplay),
                0,
                UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit),
                &deadKeyState,
                maxLength,
                &actualLength,
                &chars
            )

            if status == noErr, actualLength > 0 {
                return String(utf16CodeUnits: chars, count: actualLength).uppercased()
            }
        }

        let fallback: [UInt16: String] = [
            36: "Return", 48: "Tab", 49: "Space", 51: "Delete", 53: "Esc",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
            101: "F9", 109: "F10", 103: "F11", 111: "F12",
            123: "←", 124: "→", 125: "↓", 126: "↑"
        ]
        return fallback[keyCode] ?? "Key\(keyCode)"
    }

    private static func currentKeyboardLayout() -> UnsafePointer<UCKeyboardLayout>? {
        guard
            let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
            let layoutData = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else {
            return nil
        }

        let data = unsafeBitCast(layoutData, to: CFData.self)
        guard let bytes = CFDataGetBytePtr(data) else {
            return nil
        }
        return UnsafePointer<UCKeyboardLayout>(OpaquePointer(bytes))
    }
}

final class KeyCaptureField: NSTextField {
    var onRecord: ((UInt16, UInt) -> Void)?
    var displayFormatter: ((UInt16, UInt) -> String)?

    private var currentBinding: HotkeyBinding?
    private var isAwaitingInput = false

    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    func apply(binding: HotkeyBinding?) {
        currentBinding = binding
        refreshDisplay()
    }

    private func setup() {
        isEditable = false
        isSelectable = false
        isBezeled = true
        isBordered = true
        focusRingType = .default
        alignment = .left
        lineBreakMode = .byTruncatingTail
        refreshDisplay()
    }

    private func refreshDisplay() {
        if let binding = currentBinding {
            if let displayFormatter {
                stringValue = displayFormatter(binding.keyCode, binding.modifiers)
            } else {
                stringValue = "Key\(binding.keyCode)"
            }
            return
        }

        stringValue = isAwaitingInput ? "请输入组合键" : "点击修改组合键"
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        if currentBinding == nil {
            isAwaitingInput = true
            refreshDisplay()
        }
    }

    override func resignFirstResponder() -> Bool {
        let result = super.resignFirstResponder()
        isAwaitingInput = false
        refreshDisplay()
        return result
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self else {
            return false
        }
        return handleKeyEvent(event)
    }

    override func keyDown(with event: NSEvent) {
        _ = handleKeyEvent(event)
    }

    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        let supportedModifiers: NSEvent.ModifierFlags = [.command, .option, .control, .shift]
        let modifiers = event.modifierFlags.intersection(supportedModifiers)
        guard !modifiers.isEmpty else {
            return true
        }

        onRecord?(event.keyCode, modifiers.rawValue)
        isAwaitingInput = false
        return true
    }
}
