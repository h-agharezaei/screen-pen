import AppKit
import ScreenPenCore
import SwiftUI

extension Tool {
    var symbol: String {
        switch self {
        case .select: return "arrow.up.and.down.and.arrow.left.and.right"
        case .pen: return "pencil.tip"
        case .highlighter: return "highlighter"
        case .fadingPen: return "wand.and.rays"
        case .line: return "line.diagonal"
        case .arrow: return "arrow.up.right"
        case .rectangle: return "rectangle"
        case .ellipse: return "circle"
        case .text: return "textformat"
        case .number: return "1.circle"
        case .eraser: return "eraser"
        }
    }

    var label: String {
        switch self {
        case .select: return "Select and move (V); Delete removes"
        case .pen: return "Pen (P)"
        case .highlighter: return "Highlighter (H)"
        case .fadingPen: return "Fading pen (F)"
        case .line: return "Line (L)"
        case .arrow: return "Arrow (A)"
        case .rectangle: return "Rectangle (R)"
        case .ellipse: return "Ellipse (O)"
        case .text: return "Text (T)"
        case .number: return "Number (N)"
        case .eraser: return "Eraser (E)"
        }
    }
}

struct ToolbarActions {
    var setDrawing: (Bool) -> Void
    var pickTool: (Tool) -> Void
    var cycleBoard: () -> Void
    var customColor: () -> Void
    var toggleMagnifier: () -> Void
    /// True for an area that the user selects.
    var screenshot: (Bool) -> Void
}

struct ToolbarView: View {
    @ObservedObject var state: AppState
    let actions: ToolbarActions

    private let columns = [GridItem(.fixed(30), spacing: 4), GridItem(.fixed(30), spacing: 4)]

    var body: some View {
        VStack(spacing: 8) {
            DragHandle().frame(height: 12)
                .overlay(Capsule().fill(.secondary.opacity(0.6)).frame(width: 26, height: 4).allowsHitTesting(false))

            // The collapse button keeps its place, so a second click undoes the first.
            HStack(spacing: 4) {
                if state.toolbarCollapsed {
                    button(state.tool.symbol, "Start or stop drawing (⌃⌥D)", selected: state.isDrawing) {
                        actions.setDrawing(!state.isDrawing)
                    }
                } else {
                    button("gearshape", "Toolbar settings", selected: state.toolbarSettingsOpen) {
                        state.toolbarSettingsOpen.toggle()
                    }
                }
                button(state.toolbarCollapsed ? "chevron.down" : "chevron.up",
                       state.toolbarCollapsed ? "Expand the toolbar" : "Collapse the toolbar") {
                    state.toolbarCollapsed.toggle()
                }
            }
            if !state.toolbarCollapsed {
                if state.toolbarSettingsOpen { settings }
                tools
            }
        }
        .padding(8)
        .frame(width: 84)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.primary.opacity(0.12)))
    }

    private var settings: some View {
        VStack(spacing: 6) {
            slider("Opacity \(Int((state.toolbarOpacity * 100).rounded()))%", $state.toolbarOpacity,
                   AppState.toolbarOpacities, "Toolbar opacity")
            slider("Spotlight \(Int(state.spotlightSize.rounded()))", $state.spotlightSize,
                   AppState.spotlightSizes, "Spotlight size")
            slider("Zoom " + String(format: "%.1f×", state.zoom), $state.zoom, AppState.zooms, "Zoom of the magnifier")
        }
    }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>,
                        _ help: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 9)).monospacedDigit().fixedSize()
            Slider(value: value, in: range).controlSize(.mini).help(help).accessibilityLabel(help)
        }
    }

    @ViewBuilder private var tools: some View {
        LazyVGrid(columns: columns, spacing: 4) {
            button("cursorarrow", "Use the apps below (Esc)", selected: !state.isDrawing) { actions.setDrawing(false) }
            ForEach(Tool.allCases, id: \.self) { tool in
                button(tool.symbol, tool.label, selected: state.isDrawing && state.tool == tool) {
                    actions.pickTool(tool)
                }
            }
        }
        Divider()
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(AppState.palette.indices, id: \.self) { i in swatch(AppState.palette[i]) }
        }
        Button(action: actions.customColor) {
            RoundedRectangle(cornerRadius: 5).fill(Color(nsColor: state.color))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(.secondary))
                .frame(width: 60, height: 16)
        }
        .buttonStyle(.plain).help("Custom color")
        HStack(spacing: 0) {
            ForEach(AppState.sizes, id: \.self) { size in
                Button { state.size = size } label: {
                    Circle().fill(state.size == size ? Color.accentColor : .secondary)
                        .frame(width: size * 0.7 + 3, height: size * 0.7 + 3)
                        .frame(width: 16, height: 24).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("Size \(Int(size))")
            }
        }
        Divider()
        LazyVGrid(columns: columns, spacing: 4) {
            button("arrow.uturn.backward", "Undo (⌘Z)", enabled: state.document.canUndo) { state.undo() }
            button("arrow.uturn.forward", "Redo (⇧⌘Z)", enabled: state.document.canRedo) { state.redo() }
            button(state.inkVisible ? "eye" : "eye.slash", "Show or hide the drawing (⌃⌥H)",
                   selected: !state.inkVisible) { state.inkVisible.toggle() }
            button("rectangle.inset.filled", "Board: none, white, black (⌃⌥W)",
                   selected: state.board != .none, action: actions.cycleBoard)
            button("cursorarrow.rays", "Highlight the mouse (⌃⌥M)",
                   selected: state.highlightsPointer) { state.highlightsPointer.toggle() }
            button("flashlight.on.fill", "Spotlight (⌃⌥L)",
                   selected: state.spotlight) { state.spotlight.toggle() }
            button("plus.magnifyingglass", "Magnifier (⌃⌥G)", selected: state.magnifies, action: actions.toggleMagnifier)
            button("camera", "Screenshot (⌃⌥S)") { actions.screenshot(false) }
            button("rectangle.dashed", "Screenshot of an area (⌃⌥A)") { actions.screenshot(true) }
            button("trash", "Clear all (⌃⌥C)") { state.clear() }
        }
    }

    private func button(_ symbol: String, _ help: String, selected: Bool = false, enabled: Bool = true,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium))
                .foregroundStyle(selected ? Color.white : .primary)
                .frame(width: 30, height: 28)
                .background(selected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!enabled).opacity(enabled ? 1 : 0.35)
        .help(help).accessibilityLabel(help)
    }

    private func swatch(_ color: NSColor) -> some View {
        Button { state.color = color } label: {
            Circle().fill(Color(nsColor: color))
                .overlay(Circle().stroke(.secondary.opacity(0.6)))
                .frame(width: 18, height: 18)
                .padding(3)
                .overlay(Circle().stroke(Color.accentColor, lineWidth: state.color == color ? 2 : 0))
        }
        .buttonStyle(.plain)
    }
}

private struct DragHandle: NSViewRepresentable {
    final class Handle: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }
    func makeNSView(context: Context) -> NSView { Handle() }
    func updateNSView(_ view: NSView, context: Context) {}
}

final class ToolbarPanel: NSPanel {
    private final class Host: NSHostingView<ToolbarView> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    private static let positionKey = "toolbarTopLeft"
    private let state: AppState
    /// The top left corner, as the user left it.
    private var corner: NSPoint?
    private var isPlacing = false

    init(state: AppState, actions: ToolbarActions) {
        self.state = state
        let host = Host(rootView: ToolbarView(state: state, actions: actions))
        host.sizingOptions = .intrinsicContentSize // Otherwise it also resizes the window, past the screen edge.
        let size = host.fittingSize
        super.init(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        level = NSWindow.Level(OverlayPanel.overlayLevel.rawValue + 2)
        collectionBehavior = OverlayPanel.behavior
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        contentView = host
        // Not setFrameAutosaveName: with several monitors AppKit moves the restored frame to another one.
        if let p = UserDefaults.standard.array(forKey: Self.positionKey) as? [Double], p.count == 2 {
            corner = NSPoint(x: p[0], y: p[1])
        }
        alphaValue = state.toolbarOpacity
        place(size)
        keepOnScreen()
        NotificationCenter.default.addObserver(self, selector: #selector(moved),
                                               name: NSWindow.didMoveNotification, object: self)
    }

    /// Follows the opacity and the size of the content.
    func refresh() {
        alphaValue = state.toolbarOpacity
        guard let host = contentView else { return }
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        if size != frame.size { place(size) }
    }

    /// Puts the top left corner where the user left it, or higher when the bottom would leave the screen.
    private func place(_ size: NSSize) {
        guard let corner else { return setContentSize(size) }
        var new = NSRect(x: corner.x, y: corner.y - size.height, width: size.width, height: size.height)
        let inside = NSPoint(x: corner.x + 1, y: corner.y - 1)
        if let area = NSScreen.screens.first(where: { $0.frame.contains(inside) })?.visibleFrame {
            new.origin.y = max(new.minY, area.minY)
        }
        isPlacing = true
        setFrame(new, display: true)
        isPlacing = false
    }

    @objc private func moved() {
        guard !isPlacing else { return }
        let corner = NSPoint(x: frame.minX, y: frame.maxY)
        self.corner = corner
        UserDefaults.standard.set([Double(corner.x), Double(corner.y)], forKey: Self.positionKey)
    }

    override var canBecomeKey: Bool { false }

    /// Moves the toolbar back to the main screen if its monitor is gone.
    func keepOnScreen() {
        let visible = NSScreen.screens.contains { $0.visibleFrame.contains(frame) }
        if (!visible || corner == nil), let area = NSScreen.main?.visibleFrame {
            corner = NSPoint(x: area.minX + 16, y: area.midY + frame.height / 2)
            place(frame.size)
        }
    }
}
