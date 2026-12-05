// Renders Nocturne's 1024×1024 app icon to a PNG.
// Usage: swift tools/MakeIcon.swift out.png
import AppKit

let size: CGFloat = 1024
let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!

NSGraphicsContext.saveGraphicsState()
let gctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = gctx
let cg = gctx.cgContext
let space = CGColorSpaceCreateDeviceRGB()

func color(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor {
    NSColor(srgbRed: r, green: g, blue: b, alpha: a).cgColor
}

// Rounded-rect (squircle-ish) clip, filling the whole canvas.
let rect = CGRect(x: 0, y: 0, width: size, height: size)
let radius = size * 0.2237
cg.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
cg.clip()

// Night-sky diagonal gradient: indigo → near-black.
let bg = CGGradient(colorsSpace: space,
    colors: [color(0.16, 0.14, 0.30), color(0.04, 0.04, 0.09)] as CFArray,
    locations: [0, 1])!
cg.drawLinearGradient(bg, start: CGPoint(x: 0, y: size), end: CGPoint(x: size, y: 0), options: [])

// Soft glow behind the moon.
let moonC = CGPoint(x: 710, y: 750)
let glow = CGGradient(colorsSpace: space,
    colors: [color(0.85, 0.83, 1.0, 0.33), color(0.85, 0.83, 1.0, 0.0)] as CFArray,
    locations: [0, 1])!
cg.drawRadialGradient(glow, startCenter: moonC, startRadius: 0,
                      endCenter: moonC, endRadius: 320, options: [])

// Crescent moon: fill a disc, then carve a notch by repainting the sky
// gradient inside an offset circle (avoids even-odd fill artifacts).
let moonR: CGFloat = 146
let moonBounds = CGRect(x: moonC.x - moonR, y: moonC.y - moonR, width: moonR * 2, height: moonR * 2)
let cutR: CGFloat = 128
let cutC = CGPoint(x: moonC.x + 72, y: moonC.y + 44)
let cutBounds = CGRect(x: cutC.x - cutR, y: cutC.y - cutR, width: cutR * 2, height: cutR * 2)
cg.saveGState()
cg.addPath(CGPath(ellipseIn: moonBounds, transform: nil))
cg.clip()
cg.setFillColor(color(0.96, 0.95, 1.0))
cg.fill(moonBounds)
// Repaint the sky inside the notch (clip intersects to moon ∩ cut).
cg.addPath(CGPath(ellipseIn: cutBounds, transform: nil))
cg.clip()
cg.drawLinearGradient(bg, start: CGPoint(x: 0, y: size), end: CGPoint(x: size, y: 0), options: [])
cg.restoreGState()

// A small constellation, lower-left. Points in canvas coords (origin bottom-left).
let stars: [CGPoint] = [
    CGPoint(x: 230, y: 430),
    CGPoint(x: 360, y: 300),
    CGPoint(x: 470, y: 420),
    CGPoint(x: 560, y: 250),
    CGPoint(x: 410, y: 520),
]
let edges = [(0, 1), (1, 2), (2, 3), (1, 4)]
let accent = 2   // the "lit" word — warm gold

// Connecting lines.
cg.setStrokeColor(color(1, 1, 1, 0.45))
cg.setLineWidth(5)
cg.setLineCap(.round)
for (a, b) in edges {
    cg.move(to: stars[a]); cg.addLine(to: stars[b])
}
cg.strokePath()

// Star dots with haloes.
for (i, p) in stars.enumerated() {
    let isAccent = (i == accent)
    let haloR: CGFloat = isAccent ? 60 : 42
    let dotR: CGFloat = isAccent ? 22 : 15
    let tint: CGColor = isAccent ? color(1.0, 0.83, 0.47) : color(1, 1, 1)
    let halo = CGGradient(colorsSpace: space,
        colors: [isAccent ? color(1.0, 0.83, 0.47, 0.55) : color(1, 1, 1, 0.40),
                 isAccent ? color(1.0, 0.83, 0.47, 0.0) : color(1, 1, 1, 0.0)] as CFArray,
        locations: [0, 1])!
    cg.drawRadialGradient(halo, startCenter: p, startRadius: 0, endCenter: p, endRadius: haloR, options: [])
    cg.setFillColor(tint)
    cg.fillEllipse(in: CGRect(x: p.x - dotR, y: p.y - dotR, width: dotR * 2, height: dotR * 2))
}

// A few faint scattered stars for depth.
let dust: [(CGFloat, CGFloat, CGFloat)] = [
    (150, 820, 5), (300, 700, 4), (520, 650, 6), (820, 430, 5),
    (880, 600, 4), (640, 560, 4), (210, 600, 4), (760, 300, 5),
]
for (x, y, r) in dust {
    cg.setFillColor(color(1, 1, 1, 0.55))
    cg.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}

NSGraphicsContext.restoreGraphicsState()

guard let data = rep.representation(using: .png, properties: [:]) else {
    FileHandle.standardError.write("PNG encode failed\n".data(using: .utf8)!)
    exit(1)
}
try! data.write(to: URL(fileURLWithPath: outPath))
print("wrote \(outPath)")
