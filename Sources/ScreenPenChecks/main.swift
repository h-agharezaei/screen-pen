import AppKit
import ScreenPenCore

var failures = 0
func check(_ ok: Bool, _ name: String) {
    print(ok ? "ok    \(name)" : "FAIL  \(name)")
    if !ok { failures += 1 }
}

let red = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
func item(_ tool: Tool, _ pts: [CGPoint], _ width: CGFloat = 6, text: String = "") -> Item {
    Item(tool: tool, points: pts, color: red, width: width, text: text)
}
let a = CGPoint(x: 0, y: 0), b = CGPoint(x: 100, y: 40)

// History
let doc = Document()
doc.add(item(.eraser, [a, b]))
check(!doc.canUndo, "erasing an empty screen is not an undo step")
doc.add(item(.line, [a, a]))
check(doc.items.isEmpty, "a shape click without a drag is ignored")
doc.add(item(.pen, [a]))
check(doc.items.count == 1, "a pen click makes a dot")
doc.add(item(.line, [a, b]))
doc.clear()
check(doc.items.isEmpty, "clear removes everything")
doc.undo()
check(doc.items.count == 2, "clear can be undone")
doc.undo()
check(doc.items.count == 1 && doc.canRedo, "undo removes the last item")
doc.redo()
check(doc.items.count == 2, "redo restores it")
doc.undo()
doc.add(item(.arrow, [a, b]))
check(!doc.canRedo, "a new item drops the redo history")
doc.add(item(.text, [a], text: "  "))
check(doc.items.count == 2, "blank text is ignored")

// Numbers
let steps = Document()
func step() { steps.add(item(.number, [a], 36, text: String(steps.nextNumber))) }
check(steps.nextNumber == 1, "numbers start at 1")
step(); step(); step()
check(steps.items.map(\.text) == ["1", "2", "3"], "each number follows the last")
steps.undo()
check(steps.nextNumber == 3, "undo takes the count back")
steps.redo()
check(steps.nextNumber == 4, "redo moves it on")
steps.clear()
check(steps.nextNumber == 1, "clear starts again from 1")
steps.undo()
check(steps.nextNumber == 4, "undoing a clear restores the count")
var moved = item(.number, [a], 36, text: "1")
moved.extend(to: b)
check(moved.points == [b], "a number follows the mouse until it is released")

// Shift constraint
var square = item(.rectangle, [a])
square.extend(to: CGPoint(x: 100, y: -40), constrained: true)
check(square.points[1] == CGPoint(x: 100, y: -100), "shift makes a square in the drag direction")
var line = item(.line, [a])
line.extend(to: CGPoint(x: 100, y: 8), constrained: true)
check(abs(line.points[1].y) < 0.001, "shift snaps a line to 45 degree steps")

// Rendering
let w = 900, h = 420
let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func alpha(_ x: Int, _ y: Int) -> UInt8 {
    ctx.data!.load(fromByteOffset: ((h - 1 - y) * w + x) * 4 + 3, as: UInt8.self)
}
let wave = (0...60).map { CGPoint(x: 40 + Double($0) * 4, y: 340 + sin(Double($0) / 5) * 40) }
item(.pen, wave).draw(in: ctx)
item(.highlighter, [CGPoint(x: 340, y: 340), CGPoint(x: 560, y: 340)], 28).draw(in: ctx)
check((95...110).contains(Int(alpha(450, 340))), "highlighter is translucent")
item(.arrow, [CGPoint(x: 620, y: 300), CGPoint(x: 840, y: 380)]).draw(in: ctx)
item(.rectangle, [CGPoint(x: 40, y: 160), CGPoint(x: 240, y: 260)]).draw(in: ctx)
item(.ellipse, [CGPoint(x: 300, y: 160), CGPoint(x: 500, y: 260)]).draw(in: ctx)
item(.text, [CGPoint(x: 560, y: 190)], 44, text: "سلام ScreenPen").draw(in: ctx)
item(.line, [CGPoint(x: 40, y: 80), CGPoint(x: 860, y: 80)], 30).draw(in: ctx)
check(alpha(450, 80) == 255, "a line is opaque")
item(.eraser, [CGPoint(x: 400, y: 80), CGPoint(x: 500, y: 80)], 40).draw(in: ctx)
check(alpha(450, 80) == 0, "the eraser leaves full transparency")
check(alpha(200, 80) == 255, "the eraser leaves the rest alone")
let yellow = CGColor(srgbRed: 1, green: 0.84, blue: 0.1, alpha: 1)
for (i, n) in ["1", "2", "3", "10", "128"].enumerated() {
    let size = [28, 36, 52, 80, 80][i]
    Item(tool: .number, points: [CGPoint(x: 560 + i * 72, y: 160)], color: i % 2 == 0 ? red : yellow,
         width: CGFloat(size), text: n).draw(in: ctx)
}

// Redrawing in tiles must give the same picture as drawing everything at once.
func render(_ tiles: [CGRect], _ item: Item) -> [UInt8] {
    let c = CGContext(data: nil, width: 400, height: 300, bitsPerComponent: 8, bytesPerRow: 1600,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    for tile in tiles {
        c.saveGState()
        c.clip(to: tile)
        item.draw(in: c, area: tile)
        c.restoreGState()
    }
    return Array(UnsafeRawBufferPointer(start: c.data!, count: 1600 * 300))
}
let tiles = (0..<8).flatMap { x in (0..<6).map { CGRect(x: x * 50, y: $0 * 50, width: 50, height: 50) } }
let knot = (0...300).map { i -> CGPoint in
    let t = Double(i) / 20
    return CGPoint(x: 200 + 170 * sin(t * 1.3), y: 150 + 120 * sin(t * 1.9))
}
for tool in [Tool.pen, .highlighter] {
    let whole = render([CGRect(x: 0, y: 0, width: 400, height: 300)], item(tool, knot, 14))
    let worst = zip(whole, render(tiles, item(tool, knot, 14))).map { abs(Int($0) - Int($1)) }.max()!
    check(worst <= 8, "\(tool) redrawn in parts looks the same (largest difference \(worst) of 255)")
}
check(render(tiles, item(.pen, [CGPoint(x: 210, y: 160)], 14)).contains(255), "a dot is drawn in parts too")

if let path = CommandLine.arguments.dropFirst().first {
    let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: path))
}
print(failures == 0 ? "all checks passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
