import AppKit
import ScreenPenCore

/// A small floating field for the text tool. Return keeps the text, Escape drops it.
final class TextEditor: NSPanel, NSTextFieldDelegate {
    private let field = NSTextField()
    private var item: Item?
    var onCommit: ((Item) -> Void)?
    var onClose: (() -> Void)?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = NSWindow.Level(OverlayPanel.overlayLevel.rawValue + 1)
        collectionBehavior = OverlayPanel.behavior
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.wantsLayer = true
        field.layer?.borderWidth = 1
        field.layer?.borderColor = NSColor.controlAccentColor.cgColor
        field.layer?.cornerRadius = 3
        field.delegate = self
        contentView = field
    }

    override var canBecomeKey: Bool { true }

    func begin(_ item: Item) {
        self.item = item
        field.font = .systemFont(ofSize: item.width, weight: .bold)
        field.textColor = NSColor(cgColor: item.color)
        field.stringValue = ""
        fit()
        makeKeyAndOrderFront(nil)
        makeFirstResponder(field)
    }

    /// Keeps the text when `keep` is true, then closes.
    func finish(keep: Bool) {
        guard var item else { return }
        self.item = nil // Closing ends editing, which must not run this twice.
        item.text = field.stringValue
        orderOut(nil)
        if keep { onCommit?(item) }
        onClose?()
    }

    private func fit() {
        guard let item, let start = item.points.first, let font = field.font else { return }
        let width = (field.stringValue as NSString).size(withAttributes: [.font: font]).width
        let height = ceil(font.ascender - font.descender + font.leading)
        // The cell insets its text by 2 pt; the item is anchored on its baseline.
        setFrame(NSRect(x: start.x - 2, y: start.y + font.descender,
                        width: max(width + font.pointSize, 60), height: height), display: true)
    }

    func controlTextDidChange(_ notification: Notification) { fit() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): finish(keep: true)
        case #selector(NSResponder.cancelOperation(_:)): finish(keep: false)
        default: return false
        }
        return true
    }
}
