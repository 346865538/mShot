import AppKit
import CoreGraphics
import SwiftUI
import Foundation

@MainActor
final class DefaultSelectionOverlayController: SelectionOverlayControlling, SelectionOverlayViewDelegate {
    typealias WindowFactory = @MainActor (_ screen: NSScreen) -> SelectionOverlayWindowing

    private weak var handler: SelectionOverlaySessionHandler?
    private let makeWindow: WindowFactory
    private var windowController: NSWindowController?
    private(set) var window: SelectionOverlayWindowing?
    private var screenBounds: CGRect = .zero
    private var screenFrame: CGRect = .zero
    private var displayID: CGDirectDisplayID = kCGNullDirectDisplay
    private var hasCompletedSession = false
    private var mode: SelectionOverlayMode = .region

    init() {
        self.makeWindow = { screen in DefaultSelectionOverlayController.makeDefaultWindow(screen: screen) }
    }

    init(makeWindow: @escaping WindowFactory) {
        self.makeWindow = makeWindow
    }

    nonisolated deinit {}

    func presentOverlay(handler: SelectionOverlaySessionHandler, mode: SelectionOverlayMode) throws {
        dismissOverlay()

        self.handler = handler
        self.mode = mode
        hasCompletedSession = false

        let mouseLocation = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }) ?? NSScreen.main else {
            throw OverlayError.noMainScreen
        }
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            throw OverlayError.noMainDisplay
        }

        displayID = CGDirectDisplayID(number.uint32Value)
        screenFrame = screen.frame
        screenBounds = CGRect(origin: .zero, size: screenFrame.size)

        let window = makeWindow(screen)
        window.onEscape = { [weak self] in
            self?.handleCancel()
        }

        self.window = window
        if let window = window as? SelectionOverlayWindow {
            let selectionView = SelectionOverlayView(
                delegate: self,
                screenFrame: screenFrame,
                mode: mode,
                displayID: displayID
            )
            window.contentView = NSHostingView(rootView: selectionView)
        }

        self.windowController = NSWindowController(window: window as? NSWindow)
        windowController?.showWindow(nil)
    }

    func dismissOverlay() {
        windowController?.close()
        windowController = nil
        window = nil
        screenBounds = .zero
        screenFrame = .zero
        displayID = kCGNullDirectDisplay
        handler = nil
        hasCompletedSession = false
        mode = .region
    }

    func handleCompletedSelection(_ selection: CaptureSelection, screenBounds: CGRect) {
        guard !hasCompletedSession else {
            return
        }

        let localRect = selection.clamped(to: screenBounds)
        let minSize: CGFloat = mode == .colorPick ? 1 : 2
        guard localRect.width >= minSize, localRect.height >= minSize else {
            handleCancel()
            return
        }

        let globalRect = CGRect(
            x: screenFrame.minX + localRect.minX,
            y: screenFrame.minY + localRect.minY,
            width: localRect.width,
            height: localRect.height
        )

        hasCompletedSession = true
        let savedHandler = self.handler
        let sessionScreenFrame = screenFrame
        let sessionDisplayID = displayID
        releaseSession()
        savedHandler?.didSelect(rect: globalRect, screenFrame: sessionScreenFrame, displayID: sessionDisplayID)
    }

    func handleCancel() {
        guard !hasCompletedSession else { return }

        hasCompletedSession = true
        let savedHandler = self.handler
        releaseSession()
        savedHandler?.didCancelSelection()
    }

    private func releaseSession() {
        window?.close()
        windowController?.close()
        windowController = nil
        window = nil
        screenBounds = .zero
        screenFrame = .zero
        displayID = kCGNullDirectDisplay
        handler = nil
        mode = .region
    }

    // MARK: - SelectionOverlayViewDelegate

    func selectionViewDidBeginDrag() {}

    func selectionViewDidUpdateSelection(_ selection: CaptureSelection) {}

    func selectionViewDidEndDrag(_ selection: CaptureSelection) {
        handleCompletedSelection(selection, screenBounds: screenBounds)
    }

    func selectionViewDidPickColor(_ selection: CaptureSelection) {
        handleCompletedSelection(selection, screenBounds: screenBounds)
    }

    func selectionViewDidCancel() {
        handleCancel()
    }

    // MARK: - Helpers

    private static func makeDefaultWindow(screen: NSScreen) -> SelectionOverlayWindowing {
        let window = SelectionOverlayWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .statusBar
        return window
    }
}

enum OverlayError: Error {
    case noMainScreen
    case noMainDisplay
}
