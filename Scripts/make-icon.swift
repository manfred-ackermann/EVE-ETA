// Renders the EVE ETA app icon (1024×1024 PNG).
// Usage: swift Scripts/make-icon.swift <output.png>
// Original artwork in a New Eden HUD style: warp tunnel, gauge ring, amber ETA arc.

import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let s = CGFloat(size)
let center = CGPoint(x: s / 2, y: s / 2)

/// Deterministic PRNG so the icon renders identically every time.
struct RNG {
    var state: UInt64
    mutating func next() -> CGFloat {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat((state >> 33) % 1_000_000) / 1_000_000
    }
    mutating func range(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * next() }
}

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

let cyan = (r: 0.42 as CGFloat, g: 0.84 as CGFloat, b: 1.0 as CGFloat)
let amber = color(1.0, 0.68, 0.18)

let space = CGColorSpace(name: CGColorSpace.sRGB)!
guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("no context")
}

// macOS icon grid: 824pt body centered on a 1024 canvas.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = CGPath(roundedRect: body, cornerWidth: 186, cornerHeight: 186, transform: nil)

// Drop shadow under the tile.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: color(0, 0, 0, 0.45))
ctx.addPath(shape)
ctx.setFillColor(color(0.02, 0.04, 0.08))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(shape)
ctx.clip()

// Background: deep space, slightly lit around the center.
let bg = CGGradient(colorsSpace: space, colors: [
    color(0.07, 0.16, 0.27), color(0.03, 0.07, 0.13), color(0.01, 0.02, 0.05),
] as CFArray, locations: [0, 0.45, 1])!
ctx.drawRadialGradient(bg, startCenter: center, startRadius: 0, endCenter: center, endRadius: 600, options: [])

// Stars.
var rng = RNG(state: 42)
for _ in 0..<150 {
    let p = CGPoint(x: rng.range(100, 924), y: rng.range(100, 924))
    let r = rng.range(0.8, 2.4)
    let tint = rng.next()
    ctx.setFillColor(color(0.8 + 0.2 * tint, 0.88 + 0.1 * tint, 1.0, rng.range(0.25, 0.85)))
    ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
}

// Warp tunnel: streaks rushing outward, brighter and wider away from the center.
ctx.setLineCap(.round)
for _ in 0..<90 {
    let angle = rng.range(0, .pi * 2)
    let r0 = rng.range(70, 240)
    let length = rng.range(90, 360)
    let width = rng.range(1.5, 5.5)
    let alpha = rng.range(0.25, 0.85)
    let start = CGPoint(x: center.x + cos(angle) * r0, y: center.y + sin(angle) * r0)
    let end = CGPoint(x: center.x + cos(angle) * (r0 + length), y: center.y + sin(angle) * (r0 + length))
    let streak = CGGradient(colorsSpace: space, colors: [
        color(cyan.r, cyan.g, cyan.b, 0), color(cyan.r, cyan.g, cyan.b, alpha), color(0.9, 0.97, 1, alpha * 0.4),
    ] as CFArray, locations: [0, 0.75, 1])!
    ctx.saveGState()
    ctx.setLineWidth(width)
    ctx.move(to: start)
    ctx.addLine(to: end)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    ctx.drawLinearGradient(streak, start: start, end: end, options: [])
    ctx.restoreGState()
}

// Warp flash at the center.
let glow = CGGradient(colorsSpace: space, colors: [
    color(1, 1, 1, 0.95), color(0.6, 0.9, 1, 0.55), color(cyan.r, cyan.g, cyan.b, 0),
] as CFArray, locations: [0, 0.35, 1])!
ctx.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: 210, options: [])

// HUD gauge: steel ring, inner hairline, tick marks.
let ringRadius: CGFloat = 292
ctx.setShadow(offset: .zero, blur: 18, color: color(cyan.r, cyan.g, cyan.b, 0.45))
ctx.setStrokeColor(color(0.62, 0.70, 0.78, 0.9))
ctx.setLineWidth(12)
ctx.addArc(center: center, radius: ringRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
ctx.strokePath()
ctx.setShadow(offset: .zero, blur: 0, color: nil)

ctx.setStrokeColor(color(cyan.r, cyan.g, cyan.b, 0.4))
ctx.setLineWidth(3)
ctx.addArc(center: center, radius: ringRadius - 30, startAngle: 0, endAngle: .pi * 2, clockwise: false)
ctx.strokePath()

for i in 0..<72 {
    let a = CGFloat(i) / 72 * .pi * 2
    let major = i % 6 == 0
    let r1 = ringRadius + 22, r2 = ringRadius + (major ? 50 : 36)
    ctx.setStrokeColor(color(cyan.r, cyan.g, cyan.b, major ? 0.85 : 0.45))
    ctx.setLineWidth(major ? 5 : 3)
    ctx.move(to: CGPoint(x: center.x + cos(a) * r1, y: center.y + sin(a) * r1))
    ctx.addLine(to: CGPoint(x: center.x + cos(a) * r2, y: center.y + sin(a) * r2))
    ctx.strokePath()
}

// Amber ETA arc: from 12 o'clock, clockwise, about 70% of the way round.
let arcStart = CGFloat.pi / 2
let arcEnd = arcStart - .pi * 2 * 0.7
ctx.setShadow(offset: .zero, blur: 26, color: color(1.0, 0.6, 0.1, 0.8))
ctx.setStrokeColor(amber)
ctx.setLineWidth(20)
ctx.setLineCap(.round)
ctx.addArc(center: center, radius: ringRadius, startAngle: arcStart, endAngle: arcEnd, clockwise: true)
ctx.strokePath()
let tip = CGPoint(x: center.x + cos(arcEnd) * ringRadius, y: center.y + sin(arcEnd) * ringRadius)
ctx.setFillColor(color(1.0, 0.92, 0.7))
ctx.fillEllipse(in: CGRect(x: tip.x - 15, y: tip.y - 15, width: 30, height: 30))
ctx.setShadow(offset: .zero, blur: 0, color: nil)

// Ship chevron, heading "up" into warp.
let chevron = CGMutablePath()
chevron.move(to: CGPoint(x: 512, y: 640))
chevron.addLine(to: CGPoint(x: 590, y: 430))
chevron.addLine(to: CGPoint(x: 512, y: 478))
chevron.addLine(to: CGPoint(x: 434, y: 430))
chevron.closeSubpath()
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 22, color: color(0.0, 0.25, 0.45, 0.9))
ctx.addPath(chevron)
ctx.setFillColor(color(1, 1, 1))
ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(chevron)
ctx.clip()
let hull = CGGradient(colorsSpace: space, colors: [color(1, 1, 1), color(0.72, 0.86, 0.97)] as CFArray,
                      locations: [0, 1])!
ctx.drawLinearGradient(hull, start: CGPoint(x: 512, y: 640), end: CGPoint(x: 512, y: 430), options: [])
// Right half slightly darker for a faceted look.
ctx.setFillColor(color(0.1, 0.25, 0.4, 0.22))
ctx.fill(CGRect(x: 512, y: 400, width: 100, height: 260))
ctx.restoreGState()

// Soft top sheen.
let sheen = CGGradient(colorsSpace: space, colors: [color(1, 1, 1, 0.09), color(1, 1, 1, 0)] as CFArray,
                       locations: [0, 1])!
ctx.drawLinearGradient(sheen, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 560), options: [])
ctx.restoreGState()

// Hairline edge.
ctx.addPath(CGPath(roundedRect: body.insetBy(dx: 1.5, dy: 1.5), cornerWidth: 185, cornerHeight: 185, transform: nil))
ctx.setStrokeColor(color(0.6, 0.85, 1, 0.22))
ctx.setLineWidth(3)
ctx.strokePath()

// Write PNG.
let out = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "AppIcon.png")
guard let image = ctx.makeImage(),
      let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    fatalError("couldn't create image")
}
CGImageDestinationAddImage(dest, image, nil)
CGImageDestinationFinalize(dest)
print("Wrote \(out.path)")
