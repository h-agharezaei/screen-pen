import AppKit
import ScreenPenCore

/// A transparent panel that covers one screen. It never takes the keyboard focus.
final class OverlayPanel: NSPanel {
    static let overlayLevel = NSWindow.Level.screenSaver
    static let behavior: NSWindow.CollectionBehavior =
        [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

    private let state: AppState
    private let ink: InkView
    private let live: LiveView

    init(screen: NSScreen, state: AppState, onText: @escaping (CGPoint) -> Void) {
        self.state = state
        let frame = NSRect(origin: .zero, size: screen.frame.size)
        ink = InkView(frame: frame, state: state)
        live = LiveView(frame: frame, state: state, onText: onText)
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        level = Self.overlayLevel
        collectionBehavior = Self.behavior
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none

        let container = NSView(frame: frame)
        container.wantsLayer = true
        for view in [ink, live] {
            view.autoresizingMask = [.width, .height]
            container.addSubview(view)
        }
        contentView = container
        setFrame(screen.frame, display: false)
        refresh()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // Do not let AppKit push the panel below the menu bar.
    override func constrainFrameRect(_ rect: NSRect, to screen: NSScreen?) -> NSRect { rect }

    func refresh() {
        ignoresMouseEvents = !state.isDrawing
        // While drawing, an almost invisible fill makes the window server deliver every click here.
        let fill = state.board.color ?? NSColor(white: 0, alpha: state.isDrawing ? 0.01 : 0)
        contentView?.layer?.backgroundColor = fill.cgColor
        ink.isHidden = !state.inkVisible
        live.isHidden = !state.inkVisible
        live.needsDisplay = true
    }

    func inkChanged(_ area: CGRect?) {
        if let area {
            ink.setNeedsDisplay(area.offsetBy(dx: -frame.minX, dy: -frame.minY))
        } else {
            ink.needsDisplay = true
        }
    }

    func liveChanged() { live.needsDisplay = true }
}

/// Finished items, and the eraser while it moves (it has to cut into them).
final class InkView: NSView {
    private let state: AppState

    init(frame: NSRect, state: AppState) {
        self.state = state
        super.init(frame: frame)
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, let origin = window?.frame.origin else { return }
        ctx.clip(to: dirtyRect)
        ctx.translateBy(x: -origin.x, y: -origin.y)
        let area = dirtyRect.offsetBy(dx: origin.x, dy: origin.y)
        for item in state.document.items where item.bounds.intersects(area) { item.draw(in: ctx) }
        if let item = state.live, item.tool == .eraser { item.draw(in: ctx) }
    }
}

/// The stroke in progress, fading strokes and the brush preview. Receives the mouse.
final class LiveView: NSView {
    private let state: AppState
    private let onText: (CGPoint) -> Void
    private var brush: CGPoint?

    init(frame: NSRect, state: AppState, onText: @escaping (CGPoint) -> Void) {
        self.state = state
        self.onText = onText
        super.init(frame: frame)
        wantsLayer = true
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseMoved, .mouseEnteredAndExited, .cursorUpdate],
            owner: self))
    }
    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func cursorUpdate(with event: NSEvent) { NSCursor.crosshair.set() }

    private func location(_ event: NSEvent) -> CGPoint {
        window?.convertPoint(toScreen: event.locationInWindow) ?? .zero
    }

    override func mouseMoved(with event: NSEvent) { moveBrush(location(event)) }
    override func mouseExited(with event: NSEvent) { moveBrush(nil) }

    private func moveBrush(_ point: CGPoint?) {
        brush = point
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        let point = location(event)
        if state.tool == .text { return onText(point) }
        state.live = state.makeItem(at: point)
        strokeChanged(at: point)
    }

    override func mouseDragged(with event: NSEvent) {
        guard state.live != nil else { return }
        let point = location(event)
        state.live?.extend(to: point, constrained: event.modifierFlags.contains(.shift))
        strokeChanged(at: point)
    }

    override func mouseUp(with event: NSEvent) {
        guard let item = state.live else { return }
        state.live = nil
        state.commit(item)
        if item.tool == .eraser { state.onInkChange?(item.bounds) }
        state.onLiveChange?()
    }

    private func strokeChanged(at point: CGPoint) {
        brush = point
        if let item = state.live, item.tool == .eraser {
            state.onInkChange?(Item.bounds(of: item.points.suffix(4), width: item.width))
        }
        state.onLiveChange?()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, let origin = window?.frame.origin else { return }
        ctx.translateBy(x: -origin.x, y: -origin.y)
        for stroke in state.fading { stroke.item.draw(in: ctx, opacity: state.fadeOpacity(end: stroke.end)) }
        if let item = state.live, item.tool != .eraser { item.draw(in: ctx) }
        if state.isDrawing, let brush, state.tool != .text { drawBrush(at: brush, in: ctx) }
    }

    private func drawBrush(at point: CGPoint, in ctx: CGContext) {
        let d = max(state.tool.width(for: state.size), 4)
        let rect = CGRect(x: point.x - d / 2, y: point.y - d / 2, width: d, height: d)
        if state.tool != .eraser && state.live == nil {
            ctx.setFillColor(state.color.withAlphaComponent(state.tool == .highlighter ? 0.4 : 1).cgColor)
            ctx.fillEllipse(in: rect)
        }
        // Two rings, so the brush is visible on light and dark backgrounds.
        ctx.setLineWidth(1)
        ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.6))
        ctx.strokeEllipse(in: rect.insetBy(dx: -1, dy: -1))
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.9))
        ctx.strokeEllipse(in: rect.insetBy(dx: -2, dy: -2))
    }
}
