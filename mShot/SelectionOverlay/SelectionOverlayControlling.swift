import CoreGraphics

enum SelectionOverlayMode {
    case region
    case colorPick
}

@MainActor
protocol SelectionOverlaySessionHandler: AnyObject {
    func didSelect(rect: CGRect, screenFrame: CGRect, displayID: CGDirectDisplayID)
    func didCancelSelection()
}

@MainActor
protocol SelectionOverlayControlling {
    func presentOverlay(handler: SelectionOverlaySessionHandler, mode: SelectionOverlayMode) throws
    func dismissOverlay()
}
