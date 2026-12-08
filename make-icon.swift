import AppKit

// Draws the cup-and-saucer app icon; SF Symbols may not be used as app icons.
let size: CGFloat = 1024
guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write("usage: make-icon.swift <out.png>\n".data(using: .utf8)!)
    exit(1)
}

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.saveGState()
ctx.addPath(tilePath)
ctx.clip()
let colors = [NSColor(srgbRed: 0.42, green: 0.27, blue: 0.18, alpha: 1).cgColor,
              NSColor(srgbRed: 0.20, green: 0.12, blue: 0.08, alpha: 1).cgColor] as CFArray
let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
ctx.restoreGState()

let cream = NSColor(srgbRed: 0.98, green: 0.95, blue: 0.89, alpha: 1).cgColor
ctx.setFillColor(cream)
ctx.setStrokeColor(cream)
ctx.setLineCap(.round)

// Saucer.
ctx.fillEllipse(in: CGRect(x: 230, y: 240, width: 564, height: 76))

// Cup body: flat top, rounded bottom.
let body = CGMutablePath()
body.move(to: CGPoint(x: 300, y: 600))
body.addLine(to: CGPoint(x: 660, y: 600))
body.addLine(to: CGPoint(x: 660, y: 420))
body.addQuadCurve(to: CGPoint(x: 560, y: 300), control: CGPoint(x: 660, y: 300))
body.addLine(to: CGPoint(x: 400, y: 300))
body.addQuadCurve(to: CGPoint(x: 300, y: 420), control: CGPoint(x: 300, y: 300))
body.closeSubpath()
ctx.addPath(body)
ctx.fillPath()

// Handle.
ctx.setLineWidth(38)
ctx.addArc(center: CGPoint(x: 676, y: 485), radius: 62, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: false)
ctx.strokePath()

// Steam.
ctx.setLineWidth(30)
for x in [400.0, 480.0, 560.0] {
    let steam = CGMutablePath()
    steam.move(to: CGPoint(x: x, y: 650))
    steam.addCurve(to: CGPoint(x: x, y: 800),
                   control1: CGPoint(x: x - 40, y: 700), control2: CGPoint(x: x + 40, y: 750))
    ctx.addPath(steam)
    ctx.strokePath()
}

NSGraphicsContext.current = nil
let png = rep.representation(using: .png, properties: [:])!
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
