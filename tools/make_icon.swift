// Renders Respite's app icon (1024×1024 PNG): one white glyph — the menu-bar progress ring —
// on a calm, softly graded background. Deliberately minimal.
// Usage: swift tools/make_icon.swift <out.png>
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
let space = CGColorSpaceCreateDeviceRGB()
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [r, g, b, a])!
}

// macOS icon grid: 824 pt body centred in the 1024 canvas.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let squircle = CGPath(roundedRect: body, cornerWidth: 186, cornerHeight: 186, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0, 0, 0, 0.3))
ctx.addPath(squircle); ctx.setFillColor(color(0, 0, 0)); ctx.fillPath()
ctx.restoreGState()

// Background: #346EA4 → #1A5092 from the aurora palette.
ctx.saveGState()
ctx.addPath(squircle); ctx.clip()
let bg = CGGradient(colorsSpace: space, colors: [color(0x34 / 255, 0x6E / 255, 0xA4 / 255), color(0x1A / 255, 0x50 / 255, 0x92 / 255)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
ctx.restoreGState()

// Glyph: the menu-bar mark, large — a faint full ring, a bright progress arc from 12 o'clock, and a centre dot.
let center = CGPoint(x: 512, y: 512)
let ringRadius: CGFloat = 230
ctx.setLineWidth(62)
ctx.setLineCap(.round)
ctx.setStrokeColor(color(1, 1, 1, 0.28))
ctx.addArc(center: center, radius: ringRadius, startAngle: 0, endAngle: 2 * .pi, clockwise: false)
ctx.strokePath()
ctx.setStrokeColor(color(1, 1, 1))
ctx.addArc(center: center, radius: ringRadius, startAngle: .pi / 2, endAngle: .pi / 2 - 2 * .pi * 0.68, clockwise: true)
ctx.strokePath()
ctx.setFillColor(color(1, 1, 1))
ctx.fillEllipse(in: CGRect(x: 512 - 56, y: 512 - 56, width: 112, height: 112))

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("wrote", out)
