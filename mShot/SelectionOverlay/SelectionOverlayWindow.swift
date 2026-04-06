import AppKit

@MainActor
protocol SelectionOverlayWindowing: AnyObject {
    var onEscape: (() -> Void)? { get set }
    func close()
}

final class SelectionOverlayWindow: NSWindow, SelectionOverlayWindowing {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }
}
