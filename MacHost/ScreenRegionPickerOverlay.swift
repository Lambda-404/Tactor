import AppKit
import CoreGraphics
import Foundation

/// Full-screen translucent crosshair overlay for interactively selecting a
/// CoreGraphics screen sub-region across any connected macOS display.
@MainActor
final class ScreenRegionPickerOverlay {
    static let shared = ScreenRegionPickerOverlay()

    private var windows: [OverlayWindow] = []
    private var completion: (@MainActor (_ cgRect: CGRect?, _ displayID: UInt32?) -> Void)?
    private var keyMonitor: Any?

    private init() {}

    func beginSelection(completion: @escaping @MainActor (_ cgRect: CGRect?, _ displayID: UInt32?) -> Void) {
        cancelCurrentSelection(notify: false)
        self.completion = completion

        let screens = NSScreen.screens
        guard !screens.isEmpty else {
            finishSelection(cgRect: nil, displayID: nil)
            return
        }

        for screen in screens {
            let window = OverlayWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            window.level = .screenSaver
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = false
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.isReleasedWhenClosed = false

            let view = ScreenRegionSelectionView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.onCancel = { [weak self] in
                self?.finishSelection(cgRect: nil, displayID: nil)
            }
            view.onCommitAppKitRect = { [weak self] globalRect in
                self?.commit(appKitGlobalRect: globalRect)
            }
            window.contentView = view
            window.makeKeyAndOrderFront(nil)
            windows.append(window)
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Escape
                Task { @MainActor [weak self] in
                    self?.finishSelection(cgRect: nil, displayID: nil)
                }
                return nil
            }
            return event
        }

        NSApp.activate(ignoringOtherApps: true)
        windows.first?.makeFirstResponder(windows.first?.contentView)
        NSCursor.crosshair.push()
    }

    private func commit(appKitGlobalRect: CGRect) {
        let primaryHeight = CGDisplayBounds(CGMainDisplayID()).height
        let fallbackHeight = NSScreen.screens.first?.frame.height ?? 1080
        let refHeight = primaryHeight > 0 ? primaryHeight : fallbackHeight

        let cgRect = CGRect(
            x: appKitGlobalRect.minX.rounded(),
            y: (refHeight - appKitGlobalRect.maxY).rounded(),
            width: appKitGlobalRect.width.rounded(),
            height: appKitGlobalRect.height.rounded()
        )
        guard cgRect.width >= 20, cgRect.height >= 20 else {
            finishSelection(cgRect: nil, displayID: nil)
            return
        }

        let displayID = resolveDisplayID(for: cgRect)
        finishSelection(cgRect: cgRect, displayID: displayID)
    }

    private func resolveDisplayID(for cgRect: CGRect) -> UInt32? {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return nil }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return nil }

        let center = CGPoint(x: cgRect.midX, y: cgRect.midY)
        for id in ids.prefix(Int(count)) {
            let bounds = CGDisplayBounds(id)
            if bounds.contains(cgRect) {
                return id
            }
            let intersection = bounds.intersection(cgRect)
            if bounds.contains(center),
               !intersection.isNull,
               (intersection.width * intersection.height) >= (cgRect.width * cgRect.height * 0.9) {
                return id
            }
        }
        return nil
    }

    private func finishSelection(cgRect: CGRect?, displayID: UInt32?) {
        let callback = completion
        cancelCurrentSelection(notify: false)
        NSApp.activate(ignoringOtherApps: true)
        callback?(cgRect, displayID)
    }

    private func cancelCurrentSelection(notify: Bool) {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if !windows.isEmpty {
            NSCursor.pop()
        }
        for window in windows {
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()

        if notify {
            let callback = completion
            completion = nil
            callback?(nil, nil)
        } else {
            completion = nil
        }
    }
}

private final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
private final class ScreenRegionSelectionView: NSView {
    var onCancel: (() -> Void)?
    var onCommitAppKitRect: ((CGRect) -> Void)?

    private var startPoint: CGPoint?
    private var currentPoint: CGPoint?
    private var cursorPoint: CGPoint?
    private var trackingArea: NSTrackingArea?

    override var acceptsFirstResponder: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        cursorPoint = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        startPoint = point
        currentPoint = point
        cursorPoint = point
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        currentPoint = point
        cursorPoint = point
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        currentPoint = point
        guard let rect = localSelectionRect, rect.width >= 20, rect.height >= 20,
              let window else {
            startPoint = nil
            currentPoint = nil
            needsDisplay = true
            return
        }
        let globalRect = window.convertToScreen(rect)
        onCommitAppKitRect?(globalRect)
    }

    override func rightMouseDown(with event: NSEvent) {
        onCancel?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onCancel?()
        } else if event.keyCode == 36, let rect = localSelectionRect, rect.width >= 20, rect.height >= 20,
                  let window {
            onCommitAppKitRect?(window.convertToScreen(rect))
        }
    }

    private var localSelectionRect: CGRect? {
        guard let startPoint, let currentPoint else { return nil }
        return CGRect(
            x: min(startPoint.x, currentPoint.x),
            y: min(startPoint.y, currentPoint.y),
            width: abs(currentPoint.x - startPoint.x),
            height: abs(currentPoint.y - startPoint.y)
        )
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let overlayPalette = MacPalette.dark()

        ctx.saveGState()
        ctx.setFillColor(overlayPalette.canvasChassisRGB.nsColor.withAlphaComponent(0.42).cgColor)
        ctx.fill(bounds)

        if let rect = localSelectionRect, rect.width >= 2, rect.height >= 2 {
            // Cut out selected region cleanly
            ctx.setBlendMode(.clear)
            ctx.fill(rect)
            ctx.setBlendMode(.normal)

            // Crisp cobalt-periwinkle perimeter rim
            ctx.setStrokeColor(overlayPalette.energyMidRGB.nsColor.cgColor)
            ctx.setLineWidth(1.75)
            ctx.stroke(rect)

            // Luminous cyan corner L-brackets (optical corner emphasis)
            drawCornerBrackets(in: ctx, rect: rect, color: overlayPalette.energyTipRGB.nsColor)

            drawSizeBadge(for: rect, palette: overlayPalette)
        } else {
            drawInstructionBanner(palette: overlayPalette)
        }

        if let cursor = cursorPoint {
            ctx.setStrokeColor(overlayPalette.inkPrimaryRGB.nsColor.withAlphaComponent(0.48).cgColor)
            ctx.setLineWidth(1.0)
            ctx.setLineDash(phase: 0, lengths: [4, 4])
            ctx.move(to: CGPoint(x: bounds.minX, y: cursor.y))
            ctx.addLine(to: CGPoint(x: bounds.maxX, y: cursor.y))
            ctx.move(to: CGPoint(x: cursor.x, y: bounds.minY))
            ctx.addLine(to: CGPoint(x: cursor.x, y: bounds.maxY))
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private func drawCornerBrackets(in ctx: CGContext, rect: CGRect, color: NSColor) {
        let arm = min(14.0, min(rect.width, rect.height) * 0.35)
        guard arm >= 4 else { return }
        ctx.saveGState()
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(2.75)
        ctx.setLineCap(.round)

        // Top-left (maxY in AppKit)
        ctx.move(to: CGPoint(x: rect.minX, y: rect.maxY - arm))
        ctx.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        ctx.addLine(to: CGPoint(x: rect.minX + arm, y: rect.maxY))
        // Top-right
        ctx.move(to: CGPoint(x: rect.maxX - arm, y: rect.maxY))
        ctx.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        ctx.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - arm))
        // Bottom-left
        ctx.move(to: CGPoint(x: rect.minX, y: rect.minY + arm))
        ctx.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        ctx.addLine(to: CGPoint(x: rect.minX + arm, y: rect.minY))
        // Bottom-right
        ctx.move(to: CGPoint(x: rect.maxX - arm, y: rect.minY))
        ctx.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        ctx.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + arm))

        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawInstructionBanner(palette: MacPalette) {
        let text = "Drag to select screen mapping region · Esc to cancel"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
            .foregroundColor: palette.inkPrimaryRGB.nsColor
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let padX: CGFloat = 18
        let padY: CGFloat = 10
        let pill = CGRect(
            x: bounds.midX - (size.width + padX * 2) / 2,
            y: bounds.maxY - 88,
            width: size.width + padX * 2,
            height: size.height + padY * 2
        )
        let path = NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2)
        palette.surfaceElevatedRGB.nsColor.withAlphaComponent(0.95).setFill()
        path.fill()
        palette.energyMidRGB.nsColor.withAlphaComponent(0.70).setStroke()
        path.lineWidth = 1.25
        path.stroke()
        (text as NSString).draw(at: CGPoint(x: pill.minX + padX, y: pill.minY + padY), withAttributes: attrs)
    }

    private func drawSizeBadge(for rect: CGRect, palette: MacPalette) {
        let w = Int(rect.width.rounded())
        let h = Int(rect.height.rounded())
        let gcdVal = gcd(max(w, 1), max(h, 1))
        let aspectText = gcdVal > 0 ? " (\(w / gcdVal):\(h / gcdVal))" : ""
        let text = "\(w) × \(h) px\(aspectText)"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: palette.inkPrimaryRGB.nsColor
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let padX: CGFloat = 10
        let padY: CGFloat = 6
        let badgeY = rect.minY >= 36 ? rect.minY - size.height - padY * 2 - 8 : rect.maxY + 8
        let badge = CGRect(
            x: min(max(rect.minX, 12), bounds.maxX - size.width - padX * 2 - 12),
            y: min(max(badgeY, 12), bounds.maxY - size.height - padY * 2 - 12),
            width: size.width + padX * 2,
            height: size.height + padY * 2
        )
        let path = NSBezierPath(roundedRect: badge, xRadius: 7, yRadius: 7)
        palette.surfaceElevatedRGB.nsColor.withAlphaComponent(0.96).setFill()
        path.fill()
        palette.energyMidRGB.nsColor.withAlphaComponent(0.70).setStroke()
        path.lineWidth = 1.1
        path.stroke()
        (text as NSString).draw(at: CGPoint(x: badge.minX + padX, y: badge.minY + padY), withAttributes: attrs)
    }

    private func gcd(_ a: Int, _ b: Int) -> Int {
        var x = a
        var y = b
        while y != 0 {
            let r = x % y
            x = y
            y = r
        }
        return x
    }
}
