import AppKit
import Carbon.HIToolbox
import Combine
import ScreenPenCore
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let state = AppState()
    private let hotKeys = HotKeys()
    private let keyCatcher = KeyCatcher()
    private let textEditor = TextEditor()
    private lazy var pointer = PointerEffects(state: state)
    private var overlays: [OverlayPanel] = []
    private var toolbar: ToolbarPanel!
    private var statusItem: NSStatusItem!
    private var subscription: AnyCancellable?

    /// Key codes, not characters, so the shortcuts also work with a Persian layout.
    private let toolKeys: [Int: Tool] = [
        kVK_ANSI_V: .select,
        kVK_ANSI_P: .pen, kVK_ANSI_H: .highlighter, kVK_ANSI_F: .fadingPen, kVK_ANSI_L: .line,
        kVK_ANSI_A: .arrow, kVK_ANSI_R: .rectangle, kVK_ANSI_O: .ellipse, kVK_ANSI_T: .text, kVK_ANSI_N: .number,
        kVK_ANSI_E: .eraser,
    ]
    private let sizeKeys = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4]

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSEvent.isMouseCoalescingEnabled = false // Every mouse sample, for smoother strokes.

        state.onInkChange = { [weak self] area in self?.overlays.forEach { $0.inkChanged(area) } }
        state.onLiveChange = { [weak self] area in self?.overlays.forEach { $0.liveChanged(area) } }
        // objectWillChange fires before the change, so read the state on the next turn.
        subscription = state.objectWillChange.receive(on: RunLoop.main).sink { [weak self] _ in self?.stateChanged() }

        pointer.onMagnifierStop = { [weak self] error in
            self?.state.magnifies = false
            self?.report(error)
        }
        keyCatcher.onKey = { [weak self] in self?.handleKey($0) ?? false }
        textEditor.onCommit = { [weak self] in self?.state.commit($0) }
        textEditor.onClose = { [weak self] in
            guard let self, self.state.isDrawing else { return }
            self.keyCatcher.makeKeyAndOrderFront(nil)
        }

        toolbar = ToolbarPanel(state: state, actions: ToolbarActions(
            setDrawing: { [weak self] in self?.setDrawing($0) },
            pickTool: { [weak self] in self?.pick($0) },
            cycleBoard: { [weak self] in self?.cycleBoard() },
            customColor: { [weak self] in self?.showColorPanel() },
            toggleMagnifier: { [weak self] in self?.toggleMagnifier() },
            screenshot: { [weak self] in self?.takeScreenshot(selecting: $0) }))
        rebuildOverlays()
        toolbar.orderFrontRegardless()
        setUpStatusItem()

        hotKeys.register(kVK_ANSI_D, name: "⌃⌥D") { [weak self] in self?.toggleDrawing() }
        hotKeys.register(kVK_ANSI_C, name: "⌃⌥C") { [weak self] in self?.state.clear() }
        hotKeys.register(kVK_ANSI_Z, name: "⌃⌥Z") { [weak self] in self?.state.undo() }
        hotKeys.register(kVK_ANSI_H, name: "⌃⌥H") { [weak self] in self?.toggleInk() }
        hotKeys.register(kVK_ANSI_W, name: "⌃⌥W") { [weak self] in self?.cycleBoard() }
        hotKeys.register(kVK_ANSI_M, name: "⌃⌥M") { [weak self] in self?.toggleHighlight() }
        hotKeys.register(kVK_ANSI_L, name: "⌃⌥L") { [weak self] in self?.toggleSpotlight() }
        hotKeys.register(kVK_ANSI_G, name: "⌃⌥G") { [weak self] in self?.toggleMagnifier() }
        hotKeys.register(kVK_ANSI_S, name: "⌃⌥S") { [weak self] in self?.takeScreenshot() }
        hotKeys.register(kVK_ANSI_A, name: "⌃⌥A") { [weak self] in self?.takeAreaScreenshot() }
        hotKeys.register(kVK_ANSI_B, name: "⌃⌥B") { [weak self] in self?.toggleToolbar() }

        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    // MARK: State

    private func stateChanged() {
        overlays.forEach { $0.refresh() }
        pointer.refresh()
        toolbar.refresh()
        statusItem.button?.image = NSImage(
            systemSymbolName: state.isDrawing ? "pencil.tip.crop.circle.fill" : "pencil.tip.crop.circle",
            accessibilityDescription: "ScreenPen")
    }

    private func setDrawing(_ on: Bool) {
        textEditor.finish(keep: true)
        if on {
            state.inkVisible = true
            state.isDrawing = true
            keyCatcher.makeKeyAndOrderFront(nil)
        } else {
            state.deselect()
            state.isDrawing = false
            state.hideBoard() // A board would hide the apps the user is going back to.
            keyCatcher.orderOut(nil)
        }
    }

    @objc private func toggleDrawing() { setDrawing(!state.isDrawing) }
    @objc private func toggleInk() { state.inkVisible.toggle() }
    @objc private func toggleHighlight() { state.highlightsPointer.toggle() }
    @objc private func toggleSpotlight() { state.spotlight.toggle() }
    @objc private func toggleMagnifier() {
        if !state.magnifies && !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess() // macOS shows its own prompt with a link to System Settings.
            return
        }
        state.magnifies.toggle()
    }
    @objc private func clearAll() { state.clear() }

    private func pick(_ tool: Tool) {
        setDrawing(true)
        state.tool = tool
    }

    @objc private func cycleBoard() {
        state.cycleBoard(on: NSScreen.underMouse?.displayID)
        if state.board != .none { setDrawing(true) }
    }

    @objc private func toggleToolbar() {
        if toolbar.isVisible { toolbar.orderOut(nil) } else { toolbar.orderFrontRegardless() }
    }

    // MARK: Overlays

    private func rebuildOverlays() {
        overlays.forEach { $0.close() }
        overlays = NSScreen.screens.map { screen in
            OverlayPanel(screen: screen, state: state) { [weak self] in self?.beginText(at: $0) }
        }
        overlays.forEach { $0.orderFrontRegardless() }
        pointer.rebuild()
    }

    @objc private func screensChanged() {
        textEditor.finish(keep: true)
        state.deselect()
        state.live = nil
        if !NSScreen.screens.contains(where: { $0.displayID == state.boardDisplay }) { state.hideBoard() }
        rebuildOverlays()
        toolbar.keepOnScreen()
        if state.isDrawing { keyCatcher.makeKeyAndOrderFront(nil) }
    }

    private func beginText(at point: CGPoint) {
        textEditor.finish(keep: true)
        textEditor.begin(state.makeItem(at: point))
    }

    // MARK: Keyboard

    private func handleKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .control, .option])
        let key = Int(event.keyCode)
        if key == kVK_ANSI_Z && flags == .command { state.undo(); return true }
        if key == kVK_ANSI_Z && flags == [.command, .shift] { state.redo(); return true }
        guard flags.isEmpty else { return false }
        if key == kVK_Escape { setDrawing(false); return true }
        if key == kVK_Delete {
            // With the select tool it never clears everything, not even when nothing is selected.
            if state.tool == .select { state.deleteSelection() } else { state.clear() }
            return true
        }
        if let tool = toolKeys[key] { pick(tool); return true }
        if let index = sizeKeys.firstIndex(of: key) { state.size = AppState.sizes[index]; return true }
        return false
    }

    // MARK: Color and screenshot

    private func showColorPanel() {
        let panel = NSColorPanel.shared
        panel.level = NSWindow.Level(OverlayPanel.overlayLevel.rawValue + 3)
        panel.collectionBehavior = OverlayPanel.behavior
        panel.hidesOnDeactivate = false
        panel.showsAlpha = false
        panel.color = state.color
        panel.setTarget(self)
        panel.setAction(#selector(colorPicked(_:)))
        panel.orderFrontRegardless()
    }

    @objc private func colorPicked(_ panel: NSColorPanel) { state.color = panel.color }

    @objc private func takeScreenshot() { takeScreenshot(selecting: false) }
    @objc private func takeAreaScreenshot() { takeScreenshot(selecting: true) }

    private func takeScreenshot(selecting: Bool) {
        guard !state.isSelectingArea else { return }
        let toolbarWasVisible = toolbar.isVisible
        state.deselect() // The mark does not belong in the picture.
        if selecting {
            textEditor.finish(keep: true)
            state.isSelectingArea = true
            keyCatcher.orderOut(nil) // Escape must cancel the selection, not stop the drawing.
        }
        Screenshot.take(selecting: selecting, hiding: toolbar) { [weak self] error in
            guard let self else { return }
            if !toolbarWasVisible { self.toolbar.orderOut(nil) }
            if selecting {
                self.state.isSelectingArea = false
                if self.state.isDrawing { self.keyCatcher.makeKeyAndOrderFront(nil) }
            }
            self.report(error)
        }
    }

    private func report(_ error: Error?) {
        guard let error else { return }
        setDrawing(false)
        NSApp.activate(ignoringOtherApps: true)
        NSAlert(error: error).runModal()
    }

    // MARK: Open at login

    /// macOS keeps this setting, so it also follows a change made in System Settings.
    @objc private func toggleOpenAtLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems() // Turned off there by the user.
            default: try service.register()
            }
        } catch {
            report(error)
        }
    }

    // MARK: Menu

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        stateChanged()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        // The shortcuts are global hot keys; the menu only shows them.
        func add(_ title: String, _ action: Selector, _ key: String = "", on: Bool = false) {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = [.control, .option]
            item.target = self
            item.state = on ? .on : .off
        }
        add("Draw on screen", #selector(toggleDrawing), "d", on: state.isDrawing)
        add("Show drawing", #selector(toggleInk), "h", on: state.inkVisible)
        add("Show toolbar", #selector(toggleToolbar), "b", on: toolbar.isVisible)
        add("Next board", #selector(cycleBoard), "w")
        add("Highlight the mouse", #selector(toggleHighlight), "m", on: state.highlightsPointer)
        add("Spotlight", #selector(toggleSpotlight), "l", on: state.spotlight)
        add("Magnifier", #selector(toggleMagnifier), "g", on: state.magnifies)
        add("Screenshot", #selector(takeScreenshot as () -> Void), "s")
        add("Screenshot of an area", #selector(takeAreaScreenshot), "a")
        add("Clear all", #selector(clearAll), "c")
        if !hotKeys.failed.isEmpty {
            menu.addItem(.separator())
            menu.addItem(withTitle: "Used by another app: " + hotKeys.failed.joined(separator: " "),
                         action: nil, keyEquivalent: "")
        }
        menu.addItem(.separator())
        add("Open at login", #selector(toggleOpenAtLogin), on: SMAppService.mainApp.status == .enabled)
        menu.addItem(withTitle: "Quit ScreenPen", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }
}
