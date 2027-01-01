import AppKit
import ScreenPenCore

/// A transparent panel that covers one screen. It never takes the keyboard focus.
final class OverlayPanel: NSPanel {
    static let overlayLevel = NSWindow.Level.screenSaver
    static let behavior: NSWindow.CollectionBehavior =
        [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

    private let state: AppState
    private let display: CGDirectDisplayID?
    private let ink: InkView
    private let live: LiveView

    init(screen: NSScreen, state: AppState, onText: @escaping (CGPoint) -> Void) {
        self.state = state
        display = screen.displayID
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
        container.addSubview(ink)
        container.addSubview(live)
        contentView = container
        setFrame(screen.frame, display: false)
        refresh()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // Do not let AppKit push the panel below the menu bar.
    override func constrainFrameRect(_ rect: NSRect, to screen: NSScreen?) -> NSRect { rect }

    func refresh() {
        ignoresMouseEvents = !state.isDrawing || state.isSelectingArea
        // While drawing, an almost invisible fill makes the window server deliver every click here.
        let board = state.boardDisplay == display ? state.board.color : nil
        let fill = board ?? NSColor(white: 0, alpha: state.isDrawing ? 0.01 : 0)
        contentView?.layer?.backgroundColor = fill.cgColor
        ink.isHidden = !state.inkVisible
        live.isHidden = !state.inkVisible
        live.redraw(nil)
    }

    func inkChanged(_ area: CGRect?) { ink.redraw(area) }
    func liveChanged(_ area: CGRect?) { live.redraw(area) }
}

/// A screen-sized view made of small tiles. Redrawing a part of one large layer makes AppKit copy the
/// whole layer first, which costs more than the drawing; a small tile is cheap to redraw completely.
class TiledView: NSView {
    private static let tileSize: CGFloat = 256

    private final class Tile: NSView {
        override func draw(_ dirtyRect: NSRect) {
            guard let ctx = NSGraphicsContext.current?.cgContext, let origin = window?.frame.origin,
                  let owner = superview as? TiledView else { return }
            let area = frame.offsetBy(dx: origin.x, dy: origin.y)
            ctx.clip(to: bounds)
            ctx.translateBy(x: -area.minX, y: -area.minY)
            owner.drawContent(in: ctx, area: area)
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for x in stride(from: 0, to: frame.width, by: Self.tileSize) {
            for y in stride(from: 0, to: frame.height, by: Self.tileSize) {
                let tile = Tile(frame: NSRect(x: x, y: y, width: min(Self.tileSize, frame.width - x),
                                              height: min(Self.tileSize, frame.height - y)))
                tile.wantsLayer = true
                addSubview(tile)
            }
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    // The tiles only draw; the mouse belongs to the whole view.
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }

    /// Redraws the tiles that touch `area`, in global coordinates, or all of them for nil.
    func redraw(_ area: CGRect?) {
        guard let origin = window?.frame.origin else { return }
        let local = area?.offsetBy(dx: -origin.x, dy: -origin.y)
        for tile in subviews where local?.intersects(tile.frame) ?? true { tile.needsDisplay = true }
    }

    /// Draws everything that touches `area`, in global coordinates.
    func drawContent(in ctx: CGContext, area: CGRect) {}
}

/// Finished items, and the eraser while it moves (it has to cut into them).
final class InkView: TiledView {
    private let state: AppState

    init(frame: NSRect, state: AppState) {
        self.state = state
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func drawContent(in ctx: CGContext, area: CGRect) {
        for (index, item) in state.document.items.enumerated()
        where index != state.move?.index && item.bounds.intersects(area) {
            item.draw(in: ctx, area: area)
        }
        if let item = state.live, item.tool == .eraser { item.draw(in: ctx, area: area) }
    }
}

/// The stroke in progress, fading strokes and the brush preview. Receives the mouse.
final class LiveView: TiledView {
    private let state: AppState
    private let onText: (CGPoint) -> Void
    private var brush: CGPoint?
    /// The mouse button went down with the select tool.
    private var isSelecting = false

    init(frame: NSRect, state: AppState, onText: @escaping (CGPoint) -> Void) {
        self.state = state
        self.onText = onText
        super.init(frame: frame)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseMoved, .mouseEnteredAndExited, .cursorUpdate],
            owner: self))
    }
    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func cursorUpdate(with event: NSEvent) { setCursor() }
    private func setCursor() { (state.tool == .select ? NSCursor.arrow : .crosshair).set() }

    private func location(_ event: NSEvent) -> CGPoint {
        window?.convertPoint(toScreen: event.locationInWindow) ?? .zero
    }

    override func mouseMoved(with event: NSEvent) {
        setCursor()
        moveBrush(location(event))
    }
    override func mouseExited(with event: NSEvent) { moveBrush(nil) }

    private func moveBrush(_ point: CGPoint?) {
        redrawBrush()
        brush = point
        redrawBrush()
    }

    private func redrawBrush() {
        if let brush { redraw(brushRect(at: brush).insetBy(dx: -4, dy: -4)) }
    }

    override func mouseDown(with event: NSEvent) {
        let point = location(event)
        if state.tool == .text { return onText(point) }
        isSelecting = state.tool == .select
        if isSelecting { return state.select(at: point) }
        state.live = state.makeItem(at: point)
        strokeChanged(at: point, from: nil)
    }

    override func mouseDragged(with event: NSEvent) {
        let point = location(event)
        if isSelecting { return state.dragSelection(to: point) }
        guard state.live != nil else { return }
        let before = state.live
        state.live?.extend(to: point, constrained: event.modifierFlags.contains(.shift))
        strokeChanged(at: point, from: before)
    }

    override func mouseUp(with event: NSEvent) {
        if isSelecting { return state.dropSelection() }
        guard let item = state.live else { return }
        state.live = nil
        state.commit(item)
        if item.tool == .eraser { state.onInkChange?(item.bounds) }
        state.onLiveChange?(item.bounds)
        redrawBrush()
    }

    private func strokeChanged(at point: CGPoint, from before: Item?) {
        moveBrush(point)
        guard let item = state.live else { return }
        // A new point changes only the end of a freehand stroke, but all of a shape.
        var area = Item.bounds(of: item.points.suffix(4), width: item.width)
        if let before, !item.tool.isFreehand { area = area.union(before.bounds) }
        if item.tool == .eraser { state.onInkChange?(area) } else { state.onLiveChange?(area) }
    }

    override func drawContent(in ctx: CGContext, area: CGRect) {
        for stroke in state.fading {
            stroke.item.draw(in: ctx, opacity: state.fadeOpacity(end: stroke.end), area: area)
        }
        if let item = state.live, item.tool != .eraser { item.draw(in: ctx, area: area) }
        guard state.isDrawing, !state.isSelectingArea else { return }
        if state.tool == .select {
            if let item = state.selectedItem { drawSelection(around: item.frame, in: ctx) }
        } else if let brush, state.tool != .text {
            drawBrush(at: brush, in: ctx)
        }
    }

    /// White dashes on a dark line, visible on any background.
    private func drawSelection(around rect: CGRect, in ctx: CGContext) {
        ctx.setLineWidth(1.5)
        ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.7))
        ctx.stroke(rect)
        ctx.setLineDash(phase: 0, lengths: [5, 5])
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
        ctx.stroke(rect)
    }

    private func brushRect(at point: CGPoint) -> CGRect {
        let d = max(state.tool.width(for: state.size), 4)
        return CGRect(x: point.x - d / 2, y: point.y - d / 2, width: d, height: d)
    }

    private func drawBrush(at point: CGPoint, in ctx: CGContext) {
        let rect = brushRect(at: point)
        // For the eraser and the number the rings alone show the size, without covering what is there.
        if state.tool != .eraser && state.tool != .number && state.live == nil {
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
