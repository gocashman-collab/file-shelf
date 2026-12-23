// Draws AppIcon.icns: papers in a desk tray. Run: swift make-icon.swift
import AppKit

func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}
func shadow(_ blur: CGFloat, _ y: CGFloat, _ alpha: CGFloat) {
    let s = NSShadow(); s.shadowBlurRadius = blur; s.shadowOffset = NSSize(width: 0, height: -y); s.shadowColor = .black.withAlphaComponent(alpha); s.set()
}
func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
}
func layer(_ draw: () -> Void) { NSGraphicsContext.saveGraphicsState(); draw(); NSGraphicsContext.restoreGraphicsState() }

/// A sheet turned around its bottom center, with its contents drawn in sheet coordinates.
func sheet(x: CGFloat, y: CGFloat, turn: CGFloat, fill: Int, contents: () -> Void) {
    layer {
        let t = NSAffineTransform(); t.translateX(by: x, yBy: y); t.rotate(byDegrees: turn); t.concat()
        layer { shadow(24, 8, 0.35); color(fill).setFill(); rounded(-150, 0, 300, 400, 24).fill() }
        contents()
    }
}

// Drawn on Apple's 1024 grid: an 824 rounded square in the middle.
func drawIcon() {
    let base = rounded(100, 100, 824, 824, 186)
    layer { shadow(24, 10, 0.3); color(0x2a2a2d).setFill(); base.fill() }
    base.addClip()
    NSGradient(starting: color(0x3d3d41), ending: color(0x202022))!.draw(in: base, angle: -90)

    color(0x141415).setFill(); rounded(212, 268, 600, 250, 44).fill() // inside of the tray
    sheet(x: 412, y: 340, turn: 9, fill: 0xd9d4ca) {}
    sheet(x: 612, y: 340, turn: -9, fill: 0xe9e5dc) {}
    sheet(x: 512, y: 372, turn: 0, fill: 0xffffff) {
        layer { // a small landscape photo
            let photo = rounded(-118, 190, 236, 178, 12); photo.addClip()
            color(0x8fc1e8).setFill(); photo.fill()
            color(0xf6c667).setFill(); NSBezierPath(ovalIn: NSRect(x: 34, y: 290, width: 48, height: 48)).fill()
            color(0x3f7f6b).setFill()
            let hills = NSBezierPath(); hills.move(to: NSPoint(x: -118, y: 190)); hills.line(to: NSPoint(x: -118, y: 240))
            hills.line(to: NSPoint(x: -44, y: 306)); hills.line(to: NSPoint(x: 22, y: 244)); hills.line(to: NSPoint(x: 62, y: 276))
            hills.line(to: NSPoint(x: 118, y: 226)); hills.line(to: NSPoint(x: 118, y: 190)); hills.close(); hills.fill()
        }
    }
    let front = rounded(188, 232, 648, 236, 48)
    layer { shadow(28, -6, 0.35); color(0xe2962c).setFill(); front.fill() }
    layer { front.addClip(); NSGradient(starting: color(0xf2ab45), ending: color(0xdc8c22))!.draw(in: front, angle: -90) }
    color(0x7a4706).setFill(); rounded(422, 326, 180, 44, 22).fill() // finger slot
}

func png(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    drawIcon()
    return rep.representation(using: .png, properties: [:])!
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try png(size).write(to: set.appendingPathComponent("icon_\(size)x\(size).png"))
    try png(size * 2).write(to: set.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
let tool = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", set.path, "-o", "AppIcon.icns"])
tool.waitUntilExit()
exit(tool.terminationStatus)
