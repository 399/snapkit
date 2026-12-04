import AppKit

func drawIcon(size s: CGFloat) {
    let inset = s * 0.03125
    let rect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let base = NSBezierPath(roundedRect: rect, xRadius: s * 0.215, yRadius: s * 0.215)

    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.32, green: 0.58, blue: 1.0, alpha: 1),
        NSColor(calibratedRed: 0.06, green: 0.25, blue: 0.68, alpha: 1)
    ])!
    gradient.draw(in: base, angle: -90)

    NSColor.white.withAlphaComponent(0.16).setStroke()
    base.lineWidth = max(1, s * 0.008)
    base.stroke()

    NSColor.white.setStroke()

    let bracketInset = s * 0.243
    let field = NSRect(
        x: bracketInset,
        y: bracketInset,
        width: s - bracketInset * 2,
        height: s - bracketInset * 2
    )
    let len = s * 0.145
    let lineWidth = max(1.5, s * 0.060)

    let path = NSBezierPath()
    path.lineWidth = lineWidth
    path.lineCapStyle = .round
    path.lineJoinStyle = .round

    path.move(to: NSPoint(x: field.minX, y: field.maxY - len))
    path.line(to: NSPoint(x: field.minX, y: field.maxY))
    path.line(to: NSPoint(x: field.minX + len, y: field.maxY))

    path.move(to: NSPoint(x: field.maxX - len, y: field.maxY))
    path.line(to: NSPoint(x: field.maxX, y: field.maxY))
    path.line(to: NSPoint(x: field.maxX, y: field.maxY - len))

    path.move(to: NSPoint(x: field.minX, y: field.minY + len))
    path.line(to: NSPoint(x: field.minX, y: field.minY))
    path.line(to: NSPoint(x: field.minX + len, y: field.minY))

    path.move(to: NSPoint(x: field.maxX - len, y: field.minY))
    path.line(to: NSPoint(x: field.maxX, y: field.minY))
    path.line(to: NSPoint(x: field.maxX, y: field.minY + len))
    path.stroke()

    let radius = s * 0.115
    let circle = NSBezierPath(ovalIn: NSRect(
        x: s / 2 - radius,
        y: s / 2 - radius,
        width: radius * 2,
        height: radius * 2
    ))
    circle.lineWidth = max(1.5, s * 0.050)
    circle.stroke()
}

func makeRep(pixels: Int) -> NSBitmapImageRep? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    drawIcon(size: CGFloat(pixels))
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let outDir = URL(fileURLWithPath: "/tmp/SnapKit.iconset")
try? FileManager.default.removeItem(at: outDir)
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func save(_ pixels: Int, _ name: String) {
    guard let rep = makeRep(pixels: pixels),
          let data = rep.representation(using: .png, properties: [:]) else { return }
    try? data.write(to: outDir.appendingPathComponent(name))
}

save(16, "icon_16x16.png")
save(32, "icon_16x16@2x.png")
save(32, "icon_32x32.png")
save(64, "icon_32x32@2x.png")
save(128, "icon_128x128.png")
save(256, "icon_128x128@2x.png")
save(256, "icon_256x256.png")
save(512, "icon_256x256@2x.png")
save(512, "icon_512x512.png")
save(1024, "icon_512x512@2x.png")

if let rep = makeRep(pixels: 1024),
   let data = rep.representation(using: .png, properties: [:]) {
    try? data.write(to: URL(fileURLWithPath: "Resources/AppIcon-1024.png"))
}

print("iconset ready")
