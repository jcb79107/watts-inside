// Draws the app icon master and README banner. Run from the repo root: swift scripts/brand.swift
import AppKit

func gray(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func write(_ path: String, _ width: Int, _ height: Int, draw: () -> Void) throws {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)!.retagging(with: .sRGB)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    draw()
    NSGraphicsContext.current?.flushGraphics()
    try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

// The mark in a 1024-point tile, with its origin at the lower left.
func drawIcon() {
    NSGradient(starting: gray(0xE3E3E6), ending: gray(0xF7F7F9))!.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024), angle: 90)
    let graphite = NSGradient(starting: gray(0x232427), ending: gray(0x4A4B50))!
    let body = NSRect(x: 164, y: 331, width: 630, height: 363)
    let shape = NSBezierPath(roundedRect: body, xRadius: 76, yRadius: 76)
    // Like the menu-bar icon: solid up to 85%, dimmed for the rest and the terminal.
    gray(0xB4B4B9).setFill()
    shape.fill()
    NSBezierPath(roundedRect: NSRect(x: 802, y: 424, width: 58, height: 176), xRadius: 29, yRadius: 29).fill()
    NSGraphicsContext.saveGraphicsState()
    NSRect(x: body.minX, y: body.minY, width: body.width * 0.85, height: body.height).clip()
    graphite.draw(in: shape, angle: 90)
    NSGraphicsContext.restoreGraphicsState()
    let descriptor = NSFont.systemFont(ofSize: 310, weight: .bold).fontDescriptor.withDesign(.rounded)!
    let digits = NSAttributedString(string: "85", attributes: [.font: NSFont(descriptor: descriptor, size: 310)!, .foregroundColor: NSColor.white])
    // Center on the drawn digits, not the line box.
    let ink = digits.boundingRect(with: .zero, options: .usesDeviceMetrics)
    digits.draw(with: NSRect(x: body.midX - ink.midX, y: body.midY - ink.midY, width: 0, height: 0), options: .usesDeviceMetrics)
}

try write("Assets/AppIcon.png", 1024, 1024, draw: drawIcon)

try write("docs/images/readme-banner.png", 2172, 724) {
    gray(0xF5F5F7).setFill()
    NSRect(x: 0, y: 0, width: 2172, height: 724).fill()
    let ink = gray(0x1D1D1F)
    NSAttributedString(string: "Watt’s Inside", attributes: [.font: NSFont.systemFont(ofSize: 200, weight: .semibold), .foregroundColor: ink, .kern: -5]).draw(at: NSPoint(x: 128, y: 318))
    NSAttributedString(string: "Your battery percentage. Inside the battery.", attributes: [.font: NSFont.systemFont(ofSize: 60), .foregroundColor: ink]).draw(at: NSPoint(x: 138, y: 230))
    let tile = NSRect(x: 1540, y: 110, width: 504, height: 504)
    let shape = NSBezierPath(roundedRect: tile, xRadius: 113, yRadius: 113)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.18)
    shadow.shadowOffset = NSSize(width: 0, height: -8)
    shadow.shadowBlurRadius = 28
    shadow.set()
    NSColor.white.setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()
    shape.addClip()
    let place = NSAffineTransform()
    place.translateX(by: tile.minX, yBy: tile.minY)
    place.scale(by: tile.width / 1024)
    place.concat()
    drawIcon()
}
