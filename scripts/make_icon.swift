// make_icon.swift <base.png> <out.png> [badge]
// Renders a 1024x1024 rounded-square app icon from the base picture.
// With "badge", a round tools badge is drawn in the lower-right corner (used for the tool app).
import AppKit

let args = CommandLine.arguments
guard args.count >= 3, let base = NSImage(contentsOfFile: args[1]) else {
    print("usage: make_icon <base.png> <out.png> [badge]"); exit(1)
}
let withBadge = args.count > 3 && args[3] == "badge"
let size: CGFloat = 1024

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// macOS icon grid: 824pt rounded square centred in 1024
let inset: CGFloat = 100
let box = NSRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset)
let clip = NSBezierPath(roundedRect: box, xRadius: 185, yRadius: 185)
NSGraphicsContext.current?.saveGraphicsState()
clip.addClip()
NSColor(calibratedRed: 0.07, green: 0.09, blue: 0.15, alpha: 1).setFill()
box.fill()
base.draw(in: box, from: .zero, operation: .sourceOver, fraction: 1)
NSGraphicsContext.current?.restoreGraphicsState()

if withBadge {
    let d: CGFloat = 400
    let circle = NSRect(x: size - inset - d + 40, y: inset - 40, width: d, height: d)
    let shadow = NSShadow()
    shadow.shadowBlurRadius = 24
    shadow.shadowOffset = NSSize(width: 0, height: -8)
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.55)
    NSGraphicsContext.current?.saveGraphicsState()
    shadow.set()
    let grad = NSGradient(starting: NSColor(calibratedRed: 0.29, green: 0.39, blue: 0.91, alpha: 1),
                          ending: NSColor(calibratedRed: 0.55, green: 0.36, blue: 0.96, alpha: 1))!
    grad.draw(in: NSBezierPath(ovalIn: circle), angle: -45)
    NSGraphicsContext.current?.restoreGraphicsState()
    NSColor.white.withAlphaComponent(0.9).setStroke()
    let ring = NSBezierPath(ovalIn: circle.insetBy(dx: 6, dy: 6))
    ring.lineWidth = 12
    ring.stroke()
    let cfg = NSImage.SymbolConfiguration(pointSize: 200, weight: .bold)
    if let sym = NSImage(systemSymbolName: "wrench.and.screwdriver.fill", accessibilityDescription: nil)?
        .withSymbolConfiguration(cfg) {
        let tinted = NSImage(size: sym.size, flipped: false) { r in
            sym.draw(in: r)
            NSColor.white.set()
            r.fill(using: .sourceAtop)
            return true
        }
        let s = tinted.size
        let scale = min(230 / s.width, 230 / s.height)
        let w = s.width * scale, h = s.height * scale
        tinted.draw(in: NSRect(x: circle.midX - w / 2, y: circle.midY - h / 2, width: w, height: h))
    }
}

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
print("wrote \(args[2])")
