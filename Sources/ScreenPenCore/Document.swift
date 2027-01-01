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
