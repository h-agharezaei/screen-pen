import CoreGraphics
import CoreText
import Foundation

public enum Tool: String, CaseIterable {
    /// `select` moves and deletes items and never makes one.
    case select, pen, highlighter, fadingPen, line, arrow, rectangle, ellipse, text, number, eraser

    /// Tools that keep every point; the others keep only start and end.
    public var isFreehand: Bool {
        switch self {
        case .pen, .highlighter, .fadingPen, .eraser: return true
        default: return false
        }
    }

    /// Stroke width (or font size for text, diameter for a number) for a chosen base size.
    public func width(for size: CGFloat) -> CGFloat {
        switch self {
        case .highlighter: return size * 4
        case .eraser: return size * 5
        case .text: return size * 4 + 12
        case .number: return size * 4 + 16
        default: return size
        }
    }
}

/// One drawn object, in global screen coordinates (origin bottom-left).
public struct Item {
    public var tool: Tool
    public var points: [CGPoint]
    public var color: CGColor
    public var width: CGFloat
    public var text: String
    /// Eraser strokes that cut only this item. It carries them along when it moves.
    public var erasures: [Item] = []

    public init(tool: Tool, points: [CGPoint], color: CGColor, width: CGFloat, text: String = "") {
        self.tool = tool
        self.points = points
        self.color = color
        self.width = width
        self.text = text
    }

    /// Adds a drag position. `constrained` (Shift) gives 45° lines, squares and circles.
    public mutating func extend(to point: CGPoint, constrained: Bool = false) {
        guard let start = points.first else { points = [point]; return }
        if tool.isFreehand {
            if points.last != point { points.append(point) }
        } else if tool == .number {
            points = [point] // The circle follows the mouse until it is released.
        } else {
            points = [start, constrained ? constrain(point, from: start) : point]
        }
    }

    private func constrain(_ p: CGPoint, from s: CGPoint) -> CGPoint {
        let dx = p.x - s.x, dy = p.y - s.y
        switch tool {
        case .rectangle, .ellipse:
            let side = max(abs(dx), abs(dy))
            return CGPoint(x: s.x + (dx < 0 ? -side : side), y: s.y + (dy < 0 ? -side : side))
        default:
            let step = CGFloat.pi / 4
            let angle = (atan2(dy, dx) / step).rounded() * step
            let length = hypot(dx, dy)
            return CGPoint(x: s.x + cos(angle) * length, y: s.y + sin(angle) * length)
        }
    }

    /// A click without a drag makes a dot with a freehand tool and nothing with a shape.
    public var isEmpty: Bool {
        if tool == .text { return text.trimmingCharacters(in: .whitespaces).isEmpty }
        if tool.isFreehand || tool == .number { return points.isEmpty }
        guard points.count == 2 else { return true }
        return hypot(points[1].x - points[0].x, points[1].y - points[0].y) < 2
    }

    /// Area that contains everything the item draws.
    public var bounds: CGRect {
        guard let first = points.first else { return .null }
        if tool == .text {
            let size = CTLineGetBoundsWithOptions(textLine, [])
            return size.offsetBy(dx: first.x, dy: first.y).insetBy(dx: -width, dy: -width / 2)
        }
        return Item.bounds(of: points[...], width: width)
    }

    /// Close around what is visible, for the selection mark.
    public var frame: CGRect {
        if tool == .text, let first = points.first {
            return CTLineGetBoundsWithOptions(textLine, []).offsetBy(dx: first.x, dy: first.y).insetBy(dx: -4, dy: -2)
        }
        let box = points.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
        let margin = (tool == .arrow ? max(width * 1.8, 7) : width / 2) + 4
        return box.insetBy(dx: -margin, dy: -margin)
    }

    public func moved(by offset: CGVector) -> Item {
        var item = self
        item.points = points.map { CGPoint(x: $0.x + offset.dx, y: $0.y + offset.dy) }
        item.erasures = erasures.map { $0.moved(by: offset) }
        return item
    }

    /// Whether a click at `point` is on the item. Thin lines are a little easier to hit than they look.
    func isHit(at point: CGPoint) -> Bool {
        guard let start = points.first, let end = points.last, bounds.contains(point),
              !erasures.contains(where: { $0.covers(point) }) else { return false }
        switch tool {
        case .select, .eraser:
            return false
        case .text:
            return frame.contains(point)
        case .number:
            return hypot(point.x - start.x, point.y - start.y) <= width / 2
        case .pen, .highlighter, .fadingPen:
            return isNear(point, smoothPath(in: .infinite))
        case .rectangle, .ellipse:
            let rect = CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
                              width: abs(end.x - start.x), height: abs(end.y - start.y))
            return isNear(point, tool == .rectangle ? CGPath(rect: rect, transform: nil)
                                                    : CGPath(ellipseIn: rect, transform: nil))
        case .line, .arrow:
            let path = CGMutablePath()
            path.move(to: start)
            path.addLine(to: end)
            return isNear(point, path) || tool == .arrow && hypot(point.x - end.x, point.y - end.y) <= max(width * 2, 8)
        }
    }

    /// For an eraser stroke: whether it has removed everything below it at `point`.
    func covers(_ point: CGPoint) -> Bool {
        tool == .eraser && bounds.contains(point) && isNear(point, smoothPath(in: .infinite), extra: 0)
    }

    private func isNear(_ point: CGPoint, _ path: CGPath, extra: CGFloat = 10) -> Bool {
        path.copy(strokingWithWidth: width + extra, lineCap: .round, lineJoin: .round, miterLimit: 10).contains(point)
    }

    public static func bounds(of points: ArraySlice<CGPoint>, width: CGFloat) -> CGRect {
        let box = points.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
        let margin = max(width * 3, 16)
        return box.insetBy(dx: -margin, dy: -margin)
    }

    var textLine: CTLine {
        let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, width, nil)!
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ]))
    }

    /// `area` is the part being redrawn. Freehand strokes skip everything outside it, so only
    /// the nearby pieces of a long stroke cost time. The caller must clip to it.
    public func draw(in ctx: CGContext, opacity: CGFloat = 1, area: CGRect = .infinite) {
        guard !erasures.isEmpty else { return drawWhole(in: ctx, opacity: opacity, area: area) }
        // In a layer of its own, so the erasures do not reach what lies below.
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        drawWhole(in: ctx, opacity: opacity, area: area)
        for erasure in erasures { erasure.drawWhole(in: ctx, opacity: 1, area: area) }
        ctx.endTransparencyLayer()
    }

    private func drawWhole(in ctx: CGContext, opacity: CGFloat, area: CGRect) {
        guard let start = points.first, let end = points.last else { return }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.setAlpha(tool == .highlighter ? opacity * 0.4 : opacity)
        ctx.setStrokeColor(color)
        ctx.setFillColor(color)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        switch tool {
        case .select:
            break
        case .eraser:
            ctx.setBlendMode(.clear)
            fallthrough
        case .pen, .highlighter, .fadingPen:
            ctx.addPath(smoothPath(in: area.insetBy(dx: -width, dy: -width)))
            ctx.strokePath()
        case .line:
            ctx.move(to: start)
            ctx.addLine(to: end)
            ctx.strokePath()
        case .arrow:
            drawArrow(from: start, to: end, in: ctx)
        case .rectangle, .ellipse:
            let rect = CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
                              width: abs(end.x - start.x), height: abs(end.y - start.y))
            if tool == .rectangle { ctx.stroke(rect) } else { ctx.strokeEllipse(in: rect) }
        case .text:
            ctx.textMatrix = .identity
            ctx.textPosition = start
            CTLineDraw(textLine, ctx)
        case .number:
            drawNumber(at: start, in: ctx)
        }
    }

    /// Curves through the midpoints, so fast strokes have no visible corners.
    /// Leaves out the pieces that do not touch `area`.
    private func smoothPath(in area: CGRect) -> CGPath {
        let path = CGMutablePath()
        var from = points[0]
        var connected = false
        func add(to end: CGPoint, control: CGPoint) {
            // A curve stays inside the box of its three points.
            let touches = max(from.x, control.x, end.x) >= area.minX && min(from.x, control.x, end.x) <= area.maxX
                && max(from.y, control.y, end.y) >= area.minY && min(from.y, control.y, end.y) <= area.maxY
            if touches {
                if !connected { path.move(to: from) }
                path.addQuadCurve(to: end, control: control)
            }
            connected = touches
            from = end
        }
        for i in points.indices.dropFirst().dropLast() {
            add(to: CGPoint(x: (points[i].x + points[i + 1].x) / 2, y: (points[i].y + points[i + 1].y) / 2),
                control: points[i])
        }
        let last = points[points.count - 1]
        if last == from {
            // A click: a line of no length still draws a round dot.
            if !connected { path.move(to: from) }
            path.addLine(to: last)
        } else {
            add(to: last, control: last)
        }
        return path
    }

    /// A filled circle with a thin edge, so it also stands out on its own color.
    private func drawNumber(at center: CGPoint, in ctx: CGContext) {
        let edge = max(width / 20, 1.5)
        let circle = CGRect(x: center.x - width / 2, y: center.y - width / 2, width: width, height: width)
        ctx.fillEllipse(in: circle)
        let ink = contrastColor
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(edge)
        ctx.strokeEllipse(in: circle.insetBy(dx: edge / 2, dy: edge / 2))

        func line(_ size: CGFloat) -> CTLine {
            let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil)!
            return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink,
            ]))
        }
        var digits = line(width * 0.6)
        var box = CTLineGetBoundsWithOptions(digits, .useGlyphPathBounds)
        if box.width > width * 0.66 {
            digits = line(width * 0.6 * width * 0.66 / box.width)
            box = CTLineGetBoundsWithOptions(digits, .useGlyphPathBounds)
        }
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: center.x - box.midX, y: center.y - box.midY)
        CTLineDraw(digits, ctx)
    }

    /// Black on light colors, white on dark ones.
    private var contrastColor: CGColor {
        let c = color.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)?
            .components ?? [0, 0, 0, 1]
        let brightness = 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]
        return CGColor(gray: brightness > 0.6 ? 0 : 1, alpha: 1)
    }

    private func drawArrow(from s: CGPoint, to e: CGPoint, in ctx: CGContext) {
        let length = hypot(e.x - s.x, e.y - s.y)
        guard length > 0 else { return }
        let ux = (e.x - s.x) / length, uy = (e.y - s.y) / length
        let head = min(max(width * 4, 14), length)
        let half = head * 0.45
        let base = CGPoint(x: e.x - ux * head, y: e.y - uy * head)
        ctx.setLineCap(.butt)
        ctx.move(to: s)
        ctx.addLine(to: CGPoint(x: base.x + ux, y: base.y + uy))
        ctx.strokePath()
        ctx.move(to: e)
        ctx.addLine(to: CGPoint(x: base.x - uy * half, y: base.y + ux * half))
        ctx.addLine(to: CGPoint(x: base.x + uy * half, y: base.y - ux * half))
        ctx.closePath()
        ctx.fillPath()
    }
}
