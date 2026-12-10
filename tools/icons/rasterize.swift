// Draws an SVG into a square transparent PNG with AppKit's own SVG renderer.
// Usage: swift tools/icons/rasterize.swift <in.svg> <out.png> <pixels> [inset fraction] [shadow: 0 or 1]
import AppKit

let args = CommandLine.arguments
guard args.count >= 4, let side = Int(args[3]), let image = NSImage(contentsOfFile: args[1]) else {
    FileHandle.standardError.write("usage: rasterize.swift in.svg out.png pixels [inset] [shadow]\n".data(using: .utf8)!)
    exit(2)
}
let inset = args.count > 4 ? Double(args[4])! : 0
let shadow = args.count > 5 && args[5] == "1"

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
if shadow {
    // The drop shadow of Apple's macOS icon template, scaled from its 1024-pixel canvas.
    let drop = NSShadow()
    drop.shadowColor = NSColor(white: 0, alpha: 0.3)
    drop.shadowOffset = NSSize(width: 0, height: -10 * s / 1024)
    drop.shadowBlurRadius = 20 * s / 1024
    drop.set()
}
image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
