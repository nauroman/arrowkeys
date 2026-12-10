// Draws an SVG into a square transparent PNG with AppKit's own SVG renderer.
// Usage: swift tools/icons/rasterize.swift <in.svg> <out.png> <pixels> [inset fraction] [shadow: 0 or 1]
//                                          [squircle <face #RRGGBB> <wall #RRGGBB>]
// squircle: the keycap in macOS's app icon shape, for the Mac .icns. macOS 26 and later clip every app icon to its
// rounded square, and the keycap's own corners would cut its wall off at the bottom. So the keycap takes that shape,
// wall and all, as Ambitype's and HotkeyAI's icons do; in.svg then holds only what goes on the face (the arrows).
import AppKit

let args = CommandLine.arguments
guard args.count >= 4, let side = Int(args[3]), let image = NSImage(contentsOfFile: args[1]) else {
    FileHandle.standardError.write("usage: rasterize.swift in.svg out.png pixels [inset] [shadow] [squircle face wall]\n"
        .data(using: .utf8)!)
    exit(2)
}
let inset = args.count > 4 ? Double(args[4])! : 0
let shadow = args.count > 5 && args[5] == "1"
let squircleColors = args.count > 8 && args[6] == "squircle" ? (face: color(args[7]), wall: color(args[8])) : nil

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: side, height: side)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSGraphicsContext.current!.imageInterpolation = .high

let s = Double(side)
let box = s * (1 - 2 * inset)
let scale = min(box / image.size.width, box / image.size.height)
let w = image.size.width * scale, h = image.size.height * scale
let rect = NSRect(x: (s - w) / 2, y: (s - h) / 2, width: w, height: h)
let drop = NSShadow()
if shadow {
    // The drop shadow of Apple's macOS icon template, scaled from its 1024-pixel canvas.
    drop.shadowColor = NSColor(white: 0, alpha: 0.3)
    drop.shadowOffset = NSSize(width: 0, height: -10 * s / 1024)
    drop.shadowBlurRadius = 20 * s / 1024
}
if let colors = squircleColors {
    // In the SVG's 466 units: the face is the shape raised by the wall's height (32), and the wall shows below it.
    let ctx = NSGraphicsContext.current!.cgContext
    let k = rect.width / 466
    let outline = squircle(rect)
    var up = CGAffineTransform(translationX: 0, y: 32 * k)
    let face = outline.intersection(outline.copy(using: &up)!)
    let wall = outline.intersection(CGPath(rect: CGRect(x: 0, y: 0, width: s, height: rect.minY + 116 * k), transform: nil))
    NSGraphicsContext.saveGraphicsState()
    if shadow { drop.set() }
    ctx.addPath(outline); ctx.setFillColor(colors.face); ctx.fillPath()
    NSGraphicsContext.restoreGraphicsState()
    ctx.addPath(wall); ctx.setFillColor(colors.wall); ctx.fillPath()
    ctx.addPath(face); ctx.setFillColor(colors.face); ctx.fillPath()
} else if shadow {
    drop.set()
}
image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))

/// macOS's app icon shape, near enough: a superellipse (the system's mask leaves it whole).
func squircle(_ r: CGRect, n: Double = 5) -> CGPath {
    let p = CGMutablePath(), a = r.width / 2, b = r.height / 2
    for i in 0...720 {
        let t = Double(i) / 720 * 2 * .pi, c = cos(t), sn = sin(t)
        let x = r.midX + a * (c < 0 ? -1 : 1) * pow(abs(c), 2 / n), y = r.midY + b * (sn < 0 ? -1 : 1) * pow(abs(sn), 2 / n)
        i == 0 ? p.move(to: CGPoint(x: x, y: y)) : p.addLine(to: CGPoint(x: x, y: y))
    }
    p.closeSubpath()
    return p
}

func color(_ hex: String) -> CGColor {
    let v = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16)!
    return CGColor(srgbRed: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255,
                   blue: Double(v & 0xFF) / 255, alpha: 1)
}
