// Draws Resources/AppIcon.icns. Run from the project folder: swift scripts/make-icon.swift
import AppKit

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

/// The icon on the 1024 pt grid of macOS, with an 824 pt rounded square.
func draw(in ctx: CGContext) {
    let scale = ctx.ctm.a // Shadows ignore the scale of the context.
    let square = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                        cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 24 * scale, color: color(0, 0, 0, 0.3))
    ctx.addPath(square)
    ctx.setFillColor(color(0.1, 0.12, 0.3))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(square)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                              colors: [color(0.30, 0.36, 0.86), color(0.10, 0.11, 0.32)] as CFArray, locations: nil)!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

    // The stroke ends at the tip of the pen.
    let tip = CGPoint(x: 470, y: 372)
    ctx.move(to: CGPoint(x: 215, y: 400))
    ctx.addCurve(to: CGPoint(x: 400, y: 250), control1: CGPoint(x: 235, y: 180), control2: CGPoint(x: 330, y: 180))
    ctx.addCurve(to: tip, control1: CGPoint(x: 440, y: 290), control2: CGPoint(x: 440, y: 340))
    ctx.setStrokeColor(color(1.0, 0.80, 0.15))
    ctx.setLineWidth(58)
    ctx.setLineCap(.round)
    ctx.strokePath()

    // The pen, drawn upright with its tip at the origin, then tilted.
    ctx.translateBy(x: tip.x, y: tip.y)
    ctx.rotate(by: -.pi / 4)
    ctx.setShadow(offset: CGSize(width: 0, height: -14 * scale), blur: 30 * scale, color: color(0, 0, 0, 0.35))
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.addPath(CGPath(roundedRect: CGRect(x: -70, y: 190, width: 140, height: 320),
                       cornerWidth: 34, cornerHeight: 34, transform: nil))
    ctx.setFillColor(color(1, 1, 1))
    ctx.fillPath()
    ctx.fill(CGRect(x: -70, y: 190, width: 140, height: 100)) // Only the top corners are round.
    ctx.setFillColor(color(0.95, 0.24, 0.28))
    ctx.fill(CGRect(x: -70, y: 385, width: 140, height: 46))
    ctx.move(to: CGPoint(x: -70, y: 190))
    ctx.addLine(to: CGPoint(x: 0, y: 0))
    ctx.addLine(to: CGPoint(x: 70, y: 190))
    ctx.closePath()
    ctx.setFillColor(color(0.84, 0.87, 0.95))
    ctx.fillPath()
    ctx.move(to: CGPoint(x: -26, y: 70))
    ctx.addLine(to: CGPoint(x: 0, y: 0))
    ctx.addLine(to: CGPoint(x: 26, y: 70))
    ctx.closePath()
    ctx.setFillColor(color(1.0, 0.80, 0.15))
    ctx.fillPath()
    ctx.endTransparencyLayer()
    ctx.restoreGState()
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("ScreenPen-\(getpid()).iconset")
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let size = points * scale
        let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
        draw(in: ctx)
        let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
        try! png.write(to: set.appendingPathComponent("icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
    }
}
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", set.path, "-o", "Resources/AppIcon.icns"]
try! tool.run()
tool.waitUntilExit()
try! FileManager.default.removeItem(at: set)
exit(tool.terminationStatus)
