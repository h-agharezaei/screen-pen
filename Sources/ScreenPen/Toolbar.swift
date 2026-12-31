import AppKit
import ScreenPenCore
import SwiftUI

extension Tool {
    var symbol: String {
        switch self {
        case .pen: return "pencil.tip"
        case .highlighter: return "highlighter"
        case .fadingPen: return "wand.and.rays"
        case .line: return "line.diagonal"
        case .arrow: return "arrow.up.right"
        case .rectangle: return "rectangle"
        case .ellipse: return "circle"
        case .text: return "textformat"
        case .eraser: return "eraser"
        }
    }

    var label: String {
        switch self {
        case .pen: return "Pen (P)"
        case .highlighter: return "Highlighter (H)"
        case .fadingPen: return "Fading pen (F)"
        case .line: return "Line (L)"
        case .arrow: return "Arrow (A)"
        case .rectangle: return "Rectangle (R)"
        case .ellipse: return "Ellipse (O)"
        case .text: return "Text (T)"
        case .eraser: return "Eraser (E)"
        }
    }
}

struct ToolbarActions {
    var setDrawing: (Bool) -> Void
    var pickTool: (Tool) -> Void
    var cycleBoard: () -> Void
    var customColor: () -> Void
    var screenshot: () -> Void
}

struct ToolbarView: View {
    @ObservedObject var state: AppState
    let actions: ToolbarActions

    private let columns = [GridItem(.fixed(30), spacing: 4), GridItem(.fixed(30), spacing: 4)]

    var body: some View {
        VStack(spacing: 8) {
            DragHandle().frame(height: 12)
                .overlay(Capsule().fill(.secondary.opacity(0.6)).frame(width: 26, height: 4).allowsHitTesting(false))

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
                button("camera", "Screenshot (⌃⌥S)", action: actions.screenshot)
                button("trash", "Clear all (⌃⌥C)") { state.clear() }
            }
        }
        .padding(8)
        .frame(width: 84)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.primary.opacity(0.12)))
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

    init(state: AppState, actions: ToolbarActions) {
        let host = Host(rootView: ToolbarView(state: state, actions: actions))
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
        setFrameAutosaveName("Toolbar")
        _ = setFrameUsingName("Toolbar")
        setContentSize(size)
        keepOnScreen()
    }

    override var canBecomeKey: Bool { false }

    /// Moves the toolbar back to the main screen if its monitor is gone.
    func keepOnScreen() {
        let visible = NSScreen.screens.contains { $0.visibleFrame.contains(frame) }
        if (!visible || frame.origin == .zero), let area = NSScreen.main?.visibleFrame {
            setFrameOrigin(NSPoint(x: area.minX + 16, y: area.midY - frame.height / 2))
        }
    }
}
