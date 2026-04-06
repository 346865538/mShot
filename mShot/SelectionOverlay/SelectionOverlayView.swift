import SwiftUI
import AppKit
import CoreGraphics

@MainActor
protocol SelectionOverlayViewDelegate: AnyObject {
    func selectionViewDidBeginDrag()
    func selectionViewDidUpdateSelection(_ selection: CaptureSelection)
    func selectionViewDidEndDrag(_ selection: CaptureSelection)
    func selectionViewDidPickColor(_ selection: CaptureSelection)
    func selectionViewDidCancel()
}

struct SelectionOverlayView: NSViewRepresentable {
    weak var delegate: SelectionOverlayViewDelegate?
    var screenFrame: CGRect
    var mode: SelectionOverlayMode
    var displayID: CGDirectDisplayID

    func makeNSView(context: Context) -> SelectionOverlayNSView {
        let view = SelectionOverlayNSView(
            frame: CGRect(origin: .zero, size: screenFrame.size)
        )
        view.delegate = delegate
        view.screenFrame = screenFrame
        view.mode = mode
        view.displayID = displayID
        return view
    }

    func updateNSView(_ nsView: SelectionOverlayNSView, context: Context) {
        nsView.frame = CGRect(origin: .zero, size: screenFrame.size)
        nsView.screenFrame = screenFrame
        nsView.mode = mode
        nsView.displayID = displayID
    }
}

final class SelectionOverlayNSView: NSView {
    weak var delegate: SelectionOverlayViewDelegate?
    var screenFrame: CGRect = .zero
    var displayID: CGDirectDisplayID = kCGNullDirectDisplay
    var mode: SelectionOverlayMode = .region {
        didSet {
            if mode != .colorPick {
                hoverPoint = nil
            }
            window?.acceptsMouseMovedEvents = (mode == .colorPick)
            needsDisplay = true
        }
    }

    private let magnifierRadius: CGFloat = 150
    private let magnifierScale: CGFloat = 5

    private var isDragging = false
    private var startPoint: CGPoint = .zero
    private var currentSelection: CaptureSelection?
    private var hoverPoint: CGPoint?
    private var trackingAreaRef: NSTrackingArea?

    override var acceptsFirstResponder: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()

        if let trackingAreaRef {
            removeTrackingArea(trackingAreaRef)
        }

        let trackingArea = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(trackingArea)
        self.trackingAreaRef = trackingArea
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.acceptsMouseMovedEvents = (mode == .colorPick)
    }

    override func mouseMoved(with event: NSEvent) {
        guard mode == .colorPick else { return }
        hoverPoint = normalizedPoint(from: event)
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        if mode == .colorPick {
            hoverPoint = normalizedPoint(from: event)
            needsDisplay = true
            return
        }

        isDragging = true
        startPoint = convert(event.locationInWindow, from: nil)
        currentSelection = CaptureSelection(start: startPoint, end: startPoint)
        delegate?.selectionViewDidBeginDrag()
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard mode == .region, isDragging else { return }
        let currentPoint = convert(event.locationInWindow, from: nil)
        currentSelection = CaptureSelection(start: startPoint, end: currentPoint)
        if let selection = currentSelection {
            delegate?.selectionViewDidUpdateSelection(selection)
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if mode == .colorPick {
            let point = normalizedPoint(from: event)
            hoverPoint = point
            let selection = CaptureSelection(start: point, end: CGPoint(x: point.x + 1, y: point.y + 1))
            delegate?.selectionViewDidPickColor(selection)
            return
        }

        guard isDragging else { return }
        isDragging = false
        let endPoint = convert(event.locationInWindow, from: nil)
        currentSelection = CaptureSelection(start: startPoint, end: endPoint)
        if let selection = currentSelection {
            delegate?.selectionViewDidEndDrag(selection)
        }
        currentSelection = nil
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        NSColor.black.withAlphaComponent(0.4).setFill()
        dirtyRect.fill()

        if mode == .colorPick {
            guard let hoverPoint else { return }
            drawMagnifier(at: hoverPoint)
            return
        }

        guard let selection = currentSelection else { return }

        let rect = selection.normalizedRect

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.compositingOperation = .clear
        NSColor.clear.setFill()
        let path = NSBezierPath(rect: rect)
        path.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSColor.white.setStroke()
        let borderPath = NSBezierPath(rect: rect)
        borderPath.lineWidth = 2
        borderPath.stroke()

        drawSizeLabel(for: rect, in: dirtyRect)
    }

    private func drawMagnifier(at point: CGPoint) {
        let diameter = magnifierRadius * 2
        let lensRect = CGRect(
            x: point.x - magnifierRadius,
            y: point.y - magnifierRadius,
            width: diameter,
            height: diameter
        )

        let lensPath = NSBezierPath(ovalIn: lensRect)
        NSGraphicsContext.saveGraphicsState()
        lensPath.addClip()

        if let sampleImage = makeMagnifiedImage(at: point) {
            NSGraphicsContext.current?.cgContext.draw(sampleImage, in: lensRect)
        } else {
            NSColor.black.withAlphaComponent(0.2).setFill()
            lensPath.fill()
        }

        NSGraphicsContext.restoreGraphicsState()

        NSColor.white.setStroke()
        lensPath.lineWidth = 2
        lensPath.stroke()

        NSColor.white.withAlphaComponent(0.9).setStroke()
        let crossHair = NSBezierPath()
        crossHair.lineWidth = 1.5
        crossHair.move(to: CGPoint(x: point.x - 12, y: point.y))
        crossHair.line(to: CGPoint(x: point.x + 12, y: point.y))
        crossHair.move(to: CGPoint(x: point.x, y: point.y - 12))
        crossHair.line(to: CGPoint(x: point.x, y: point.y + 12))
        crossHair.stroke()
    }

    private func makeMagnifiedImage(at point: CGPoint) -> CGImage? {
        guard let screenshot = makeSnapshotExcludingOverlay(),
              screenFrame.width > 0,
              screenFrame.height > 0 else {
            return nil
        }

        let imageWidth = screenshot.width
        let imageHeight = screenshot.height
        let imageWidthFloat = CGFloat(imageWidth)
        let imageHeightFloat = CGFloat(imageHeight)
        let scaleX = imageWidthFloat / screenFrame.width
        let scaleY = imageHeightFloat / screenFrame.height

        // point 使用 NSView 本地坐标（左下角原点），按同一坐标系进行采样
        let sampleRadiusInPoints = magnifierRadius / magnifierScale
        let sampleRectInPoints = CGRect(
            x: point.x - sampleRadiusInPoints,
            y: point.y - sampleRadiusInPoints,
            width: sampleRadiusInPoints * 2,
            height: sampleRadiusInPoints * 2
        )

        let sourceMinX = Int(floor(sampleRectInPoints.minX * scaleX))
        let sourceMaxX = Int(ceil(sampleRectInPoints.maxX * scaleX))
        let sourceMinYBottom = Int(floor(sampleRectInPoints.minY * scaleY))
        let sourceMaxYBottom = Int(ceil(sampleRectInPoints.maxY * scaleY))

        let x0 = max(0, min(sourceMinX, imageWidth))
        let x1 = max(0, min(sourceMaxX, imageWidth))
        let y0 = max(0, min(imageHeight - sourceMaxYBottom, imageHeight))
        let y1 = max(0, min(imageHeight - sourceMinYBottom, imageHeight))

        let sourceWidth = x1 - x0
        let sourceHeight = y1 - y0
        guard sourceWidth > 0, sourceHeight > 0 else {
            return nil
        }

        let sourceRect = CGRect(
            x: x0,
            y: y0,
            width: sourceWidth,
            height: sourceHeight
        )

        return screenshot.cropping(to: sourceRect)
    }

    private func makeSnapshotExcludingOverlay() -> CGImage? {
        if let windowNumber = window?.windowNumber {
            let windowID = CGWindowID(windowNumber)
            if let image = CGWindowListCreateImage(
                screenFrame,
                .optionOnScreenBelowWindow,
                windowID,
                [.bestResolution, .boundsIgnoreFraming]
            ) {
                return image
            }
        }

        guard displayID != kCGNullDirectDisplay else {
            return nil
        }
        return CGDisplayCreateImage(displayID)
    }

    private func normalizedPoint(from event: NSEvent) -> CGPoint {
        let localPoint = convert(event.locationInWindow, from: nil)

        return CGPoint(
            x: min(max(localPoint.x, 0), bounds.width),
            y: min(max(localPoint.y, 0), bounds.height)
        )
    }

    private func drawSizeLabel(for rect: CGRect, in bounds: CGRect) {
        let width = Int(rect.width.rounded())
        let height = Int(rect.height.rounded())
        let label = "\(width) × \(height)"

        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white,
            .backgroundColor: NSColor.black.withAlphaComponent(0.6)
        ]

        let attributedString = NSAttributedString(string: label, attributes: attributes)
        let stringSize = attributedString.size()
        let padding: CGFloat = 4

        var labelX = rect.maxX - stringSize.width - padding
        var labelY = rect.minY - stringSize.height - padding * 2

        if labelX < 0 {
            labelX = rect.minX + padding
        }
        if labelY < 0 {
            labelY = rect.maxY + padding
        }

        labelX = max(0, min(labelX, bounds.width - stringSize.width - padding * 2))
        labelY = max(0, min(labelY, bounds.height - stringSize.height - padding * 2))

        let labelRect = CGRect(
            x: labelX - padding,
            y: labelY - padding,
            width: stringSize.width + padding * 2,
            height: stringSize.height + padding * 2
        )

        NSColor.black.withAlphaComponent(0.6).setFill()
        let bgPath = NSBezierPath(roundedRect: labelRect, xRadius: 4, yRadius: 4)
        bgPath.fill()

        attributedString.draw(at: CGPoint(x: labelX, y: labelY))
    }

    nonisolated deinit {}
}
