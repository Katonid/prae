// Zeichnet das App-Symbol: zwei Briefe, hin und her.
//   swift icon.swift   (im Ordner SchriftwechseliOS)
import AppKit
let ziel = "Schriftwechsel/Assets.xcassets/AppIcon.appiconset/"
func farbe(_ h: Int) -> NSColor { NSColor(srgbRed: CGFloat(h >> 16) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
func brief(_ r: NSRect, _ grund: Int, _ linie: Int) {
    farbe(grund).setFill(); NSBezierPath(roundedRect: r, xRadius: 46, yRadius: 46).fill()
    let p = NSBezierPath(); p.lineWidth = 30; p.lineJoinStyle = .round; p.lineCapStyle = .round
    p.move(to: NSPoint(x: r.minX + 52, y: r.maxY - 62)); p.line(to: NSPoint(x: r.midX, y: r.midY - 22)); p.line(to: NSPoint(x: r.maxX - 52, y: r.maxY - 62))
    farbe(linie).setStroke(); p.stroke()
}
func bild(_ px: Int, mac: Bool, _ name: String) {
    let b = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: mac ? 4 : 3, hasAlpha: mac, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: mac ? 0 : 32)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: b)
    let t = NSAffineTransform(); t.scale(by: CGFloat(px) / 1024)
    if mac { t.translateX(by: 100, yBy: 100); t.scale(by: 824 / 1024) }
    t.concat()
    NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 1024, height: 1024), xRadius: mac ? 230 : 0, yRadius: mac ? 230 : 0).addClip()
    NSGradient(starting: farbe(0x1F7F93), ending: farbe(0x0E3F52))!.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024), angle: -90)
    brief(NSRect(x: 150, y: 520, width: 500, height: 330), 0xF6F1E7, 0x1C7286)
    brief(NSRect(x: 374, y: 174, width: 500, height: 330), 0xF2B66D, 0x7A4A14)
    try! b.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ziel + name))
}
bild(1024, mac: false, "AppIcon1024.png")
for g in [16, 32, 64, 128, 256, 512, 1024] { bild(g, mac: true, "mac\(g).png") }
