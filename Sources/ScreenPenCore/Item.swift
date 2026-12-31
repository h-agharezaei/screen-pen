import CoreGraphics
import CoreText
import Foundation

public enum Tool: String, CaseIterable {
    case pen, highlighter, fadingPen, line, arrow, rectangle, ellipse, text, eraser

    /// Tools that keep every point; the others keep only start and end.
    public var isFreehand: Bool {
        switch self {
        case .pen, .highlighter, .fadingPen, .eraser: return true
        default: return false
        }
    }

    /// Stroke width (or font size, for text) for a chosen base size.
    public func width(for size: CGFloat) -> CGFloat {
        switch self {
        case .highlighter: return size * 4
        case .eraser: return size * 5
        case .text: return size * 4 + 12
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
        if tool.isFreehand { return points.isEmpty }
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

    public func draw(in ctx: CGContext, opacity: CGFloat = 1) {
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
        case .eraser:
            ctx.setBlendMode(.clear)
            fallthrough
        case .pen, .highlighter, .fadingPen:
            ctx.addPath(smoothPath)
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
        }
    }

    /// Curves through the midpoints, so fast strokes have no visible corners.
    private var smoothPath: CGPath {
        let path = CGMutablePath()
        path.move(to: points[0])
        for i in points.indices.dropFirst().dropLast() {
            let mid = CGPoint(x: (points[i].x + points[i + 1].x) / 2, y: (points[i].y + points[i + 1].y) / 2)
            path.addQuadCurve(to: mid, control: points[i])
        }
        path.addLine(to: points[points.count - 1])
        return path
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
