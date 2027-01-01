import CoreGraphics

/// The committed drawing and its history.
public final class Document {
    public private(set) var items: [Item] = []
    private var undoStack: [[Item]] = []
    private var redoStack: [[Item]] = []
    private let historyLimit = 200

    public init() {}

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    /// Follows the highest number on the screen, so undo and clear also take the count back.
    public var nextNumber: Int {
        (items.filter { $0.tool == .number }.compactMap { Int($0.text) }.max() ?? 0) + 1
    }

    public func add(_ item: Item) {
        guard !item.isEmpty else { return }
        // Erasing an empty screen should not become an undo step.
        if item.tool == .eraser && items.isEmpty { return }
        commit(items + [item])
    }

    /// The topmost visible item at `point`.
    public func index(at point: CGPoint) -> Int? {
        for i in items.indices.reversed() {
            if items[i].covers(point) { return nil } // Erased: nothing below is visible here.
            if items[i].isHit(at: point) { return i }
        }
        return nil
    }

    /// The item as it looks now, with the later eraser strokes that cut it.
    public func lifted(_ index: Int) -> Item {
        var item = items[index]
        let area = item.bounds
        item.erasures += items[(index + 1)...].filter { $0.tool == .eraser && $0.bounds.intersects(area) }
        return item
    }

    /// Puts a moved item on top, so older eraser strokes do not cut it in its new place.
    public func replace(_ index: Int, with item: Item) {
        var new = items
        new.remove(at: index)
        commit(new + [item])
    }

    public func remove(_ index: Int) {
        var new = items
        new.remove(at: index)
        commit(new)
    }

    public func clear() {
        guard !items.isEmpty else { return }
        commit([])
    }

    public func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(items)
        items = previous
    }

    public func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(items)
        items = next
    }

    private func commit(_ newItems: [Item]) {
        undoStack.append(items)
        if undoStack.count > historyLimit { undoStack.removeFirst() }
        redoStack.removeAll()
        items = newItems
    }
}
