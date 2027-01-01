import AppKit

/// The mouse highlight and the spotlight. They follow the pointer in any app, also when not drawing.
final class PointerEffects {
    private let state: AppState
    private var panels: [PointerPanel] = []
    private var timer: Timer?
    private var last: (point: CGPoint, pressed: Bool)?

    init(state: AppState) { self.state = state }

    func rebuild() {
        panels.forEach { $0.close() }
        panels = NSScreen.screens.map(PointerPanel.init)
        refresh()
    }

    func refresh() {
        // In an area screenshot they would only mark the corner where the drag ended.
        let on = (state.highlightsPointer || state.spotlight) && !state.isSelectingArea
        for panel in panels {
            panel.show(highlight: state.highlightsPointer, spotlight: state.spotlight, size: state.spotlightSize)
            if !on { panel.orderOut(nil) } else if !panel.isVisible { panel.orderFrontRegardless() }
        }
        guard on else {
            timer?.invalidate()
            timer = nil
            return
        }
        last = nil
        follow()
        guard timer == nil else { return }
        // Polling needs no permission and also works over other apps, menus and our own toolbar.
        let timer = Timer(timeInterval: 1 / 120, repeats: true) { [weak self] _ in self?.follow() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func follow() {
        let point = NSEvent.mouseLocation, pressed = NSEvent.pressedMouseButtons != 0
        if let last, last.point == point, last.pressed == pressed { return }
        last = (point, pressed)
        panels.forEach { $0.move(to: point, pressed: pressed) }
    }
}

/// Covers one screen, above the drawing and below the toolbar. Clicks always pass through.
private final class PointerPanel: NSPanel {
    private static let highlightSize: CGFloat = 56

    private let highlight = CALayer()
    private let shade = CALayer()
    private var spotlight = false

    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        level = NSWindow.Level(OverlayPanel.overlayLevel.rawValue + 1)
        collectionBehavior = OverlayPanel.behavior
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        ignoresMouseEvents = true

        // A ring with a border wide enough to cover this screen from any pointer position on it.
        // Only its position changes, so nothing full-screen is redrawn while the mouse moves.
        shade.borderWidth = hypot(screen.frame.width, screen.frame.height)
        shade.borderColor = CGColor(gray: 0, alpha: 0.6)

        highlight.bounds = CGRect(x: 0, y: 0, width: Self.highlightSize, height: Self.highlightSize)
        highlight.cornerRadius = Self.highlightSize / 2
        highlight.borderWidth = 2

        let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        view.layer?.addSublayer(shade)
        view.layer?.addSublayer(highlight)
        contentView = view
        setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // Do not let AppKit push the panel below the menu bar.
    override func constrainFrameRect(_ rect: NSRect, to screen: NSScreen?) -> NSRect { rect }

    /// `size` is the diameter of the bright circle.
    func show(highlight showsHighlight: Bool, spotlight: Bool, size: CGFloat) {
        self.spotlight = spotlight
        let side = size + 2 * shade.borderWidth
        withoutAnimation {
            shade.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            shade.cornerRadius = side / 2
            highlight.isHidden = !showsHighlight
            if !spotlight { shade.isHidden = true }
        }
    }

    /// The highlight shrinks and turns orange while a mouse button is down.
    func move(to point: CGPoint, pressed: Bool) {
        let local = CGPoint(x: point.x - frame.minX, y: point.y - frame.minY)
        let color = pressed ? NSColor.systemOrange : .systemYellow
        withoutAnimation {
            // Only the monitor with the pointer is dimmed.
            shade.isHidden = !spotlight || !NSMouseInRect(point, frame, false)
            shade.position = local
            highlight.position = local
            highlight.backgroundColor = color.withAlphaComponent(pressed ? 0.55 : 0.35).cgColor
            highlight.borderColor = color.cgColor
            highlight.setAffineTransform(pressed ? CGAffineTransform(scaleX: 0.75, y: 0.75) : .identity)
        }
    }

    private func withoutAnimation(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}
