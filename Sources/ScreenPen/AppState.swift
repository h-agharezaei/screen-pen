import AppKit
import ScreenPenCore

enum Board: String, CaseIterable {
    case none, white, black

    var color: NSColor? {
        switch self {
        case .none: return nil
        case .white: return .white
        case .black: return NSColor(white: 0.1, alpha: 1)
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? { deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID }

    static var underMouse: NSScreen? {
        let mouse = NSEvent.mouseLocation
        return screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? screens.first
    }
}

/// Everything the toolbar, the menu and the overlays share.
final class AppState: ObservableObject {
    static let palette: [NSColor] = [
        NSColor(srgbRed: 0.93, green: 0.16, blue: 0.22, alpha: 1),
        NSColor(srgbRed: 1.00, green: 0.55, blue: 0.10, alpha: 1),
        NSColor(srgbRed: 1.00, green: 0.84, blue: 0.10, alpha: 1),
        NSColor(srgbRed: 0.16, green: 0.73, blue: 0.36, alpha: 1),
        NSColor(srgbRed: 0.12, green: 0.53, blue: 0.96, alpha: 1),
        NSColor(srgbRed: 0.62, green: 0.32, blue: 0.90, alpha: 1),
        NSColor(srgbRed: 0.00, green: 0.00, blue: 0.00, alpha: 1),
        NSColor(srgbRed: 1.00, green: 1.00, blue: 1.00, alpha: 1),
    ]
    static let sizes: [CGFloat] = [3, 5, 9, 16]
    /// The toolbar never gets so faint that it cannot be found again.
    static let toolbarOpacities = 0.3...1.0
    /// Diameter of the bright circle.
    static let spotlightSizes = 120.0...600.0
    /// Seconds a fading stroke stays whole, then the seconds it takes to disappear.
    static let fadeHold = 1.2, fadeDuration = 0.8

    let document = Document()
    /// Finished fading strokes; they never enter the document or its history.
    private(set) var fading: [(item: Item, end: TimeInterval)] = []
    /// The stroke being drawn now.
    var live: Item?

    @Published var isDrawing = false
    @Published var inkVisible = true
    /// While the user drags the rectangle of an area screenshot.
    @Published var isSelectingArea = false
    @Published private(set) var board = Board.none
    /// The one monitor that shows the board.
    @Published private(set) var boardDisplay: CGDirectDisplayID?
    @Published var highlightsPointer = false
    @Published var spotlight = false
    @Published var spotlightSize: Double { didSet { defaults.set(spotlightSize, forKey: "spotlightSize") } }
    @Published var toolbarSettingsOpen = false
    @Published var toolbarCollapsed: Bool { didSet { defaults.set(toolbarCollapsed, forKey: "toolbarCollapsed") } }
    @Published var toolbarOpacity: Double { didSet { defaults.set(toolbarOpacity, forKey: "toolbarOpacity") } }
    @Published var tool: Tool { didSet { defaults.set(tool.rawValue, forKey: "tool") } }
    @Published var size: CGFloat { didSet { defaults.set(Double(size), forKey: "size") } }
    @Published var color: NSColor {
        didSet {
            let c = color.usingColorSpace(.sRGB) ?? color
            defaults.set([c.redComponent, c.greenComponent, c.blueComponent].map(Double.init), forKey: "color")
        }
    }

    /// Called with the changed area, or nil when everything must be redrawn.
    var onInkChange: ((CGRect?) -> Void)?
    var onLiveChange: ((CGRect?) -> Void)?

    private let defaults = UserDefaults.standard
    private var fadeTimer: Timer?

    init() {
        toolbarCollapsed = defaults.bool(forKey: "toolbarCollapsed")
        let opacity = defaults.object(forKey: "toolbarOpacity") as? Double ?? 1
        toolbarOpacity = AppState.toolbarOpacities.contains(opacity) ? opacity : 1
        let diameter = defaults.double(forKey: "spotlightSize")
        spotlightSize = AppState.spotlightSizes.contains(diameter) ? diameter : 260
        tool = Tool(rawValue: defaults.string(forKey: "tool") ?? "") ?? .pen
        let storedSize = CGFloat(defaults.double(forKey: "size"))
        size = AppState.sizes.contains(storedSize) ? storedSize : 5
        if let c = defaults.array(forKey: "color") as? [Double], c.count == 3 {
            color = NSColor(srgbRed: c[0], green: c[1], blue: c[2], alpha: 1)
        } else {
            color = AppState.palette[0]
        }
    }

    func makeItem(at point: CGPoint) -> Item {
        Item(tool: tool, points: [point], color: color.cgColor, width: tool.width(for: size),
             text: tool == .number ? String(document.nextNumber) : "")
    }

    func commit(_ item: Item) {
        guard !item.isEmpty else { return }
        if item.tool == .fadingPen {
            fading.append((item, ProcessInfo.processInfo.systemUptime))
            startFading()
        } else {
            document.add(item)
            inkChanged(item.bounds)
        }
    }

    /// Shows the next board on `display`. A board on another monitor moves here first, unchanged.
    func cycleBoard(on display: CGDirectDisplayID?) {
        if board == .none || boardDisplay == display {
            let all = Board.allCases
            board = all[(all.firstIndex(of: board)! + 1) % all.count]
        }
        boardDisplay = display
    }

    func hideBoard() { board = .none }

    func undo() { document.undo(); inkChanged(nil) }
    func redo() { document.redo(); inkChanged(nil) }

    func clear() {
        document.clear()
        fading.removeAll()
        live = nil
        inkChanged(nil)
        onLiveChange?(nil)
    }

    private func inkChanged(_ area: CGRect?) {
        objectWillChange.send()
        onInkChange?(area)
    }

    func fadeOpacity(end: TimeInterval) -> CGFloat {
        let age = ProcessInfo.processInfo.systemUptime - end
        return CGFloat(min(1, max(0, 1 - (age - AppState.fadeHold) / AppState.fadeDuration)))
    }

    private func startFading() {
        guard fadeTimer == nil else { return }
        let timer = Timer(timeInterval: 1 / 30, repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            // Strokes that are still whole need no redraw.
            let changed = self.fading.filter { self.fadeOpacity(end: $0.end) < 1 }
            self.fading.removeAll { self.fadeOpacity(end: $0.end) <= 0 }
            changed.forEach { self.onLiveChange?($0.item.bounds) }
            if self.fading.isEmpty {
                timer.invalidate()
                self.fadeTimer = nil
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        fadeTimer = timer
    }
}
