import AppKit

// Render the folded paper plane at each Mac icon resolution.
func icon(_ pixels: Int) -> Data {
    let image = NSImage(size: NSSize(width: pixels, height: pixels))
    image.lockFocus()
    let scale = CGFloat(pixels) / 1024
    NSAffineTransform().performScale(scale)
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                            xRadius: 186, yRadius: 186)
    NSGradient(colors: [color(0x18A28A), color(0x006956), color(0x06483F)])!
        .draw(in: tile, angle: -70)
    NSColor.white.withAlphaComponent(0.23).setStroke()
    tile.lineWidth = 3
    tile.stroke()

    func fold(_ points: [(Int, Int)], _ hue: Int) {
        let path = NSBezierPath()
        for (i, pair) in points.enumerated() {
            let p = NSPoint(x: pair.0, y: pair.1)
            if i == 0 { path.move(to: p) } else { path.line(to: p) }
        }
        path.close()
        path.lineWidth = 16
        path.lineJoinStyle = .round
        color(hue).set()
        path.fill()
        path.stroke()
    }
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
    shadow.shadowBlurRadius = scale * 24
    shadow.shadowOffset = NSSize(width: 0, height: -scale * 18)
    shadow.set()
    fold([(235, 555), (774, 776), (592, 244), (456, 439)], 0xDDFFF1)
    NSGraphicsContext.restoreGraphicsState()
    fold([(418, 472), (774, 776), (451, 286)], 0x8DDAC7)
    fold([(466, 430), (451, 286), (558, 399)], 0x4AAE98)
    fold([(235, 555), (774, 776), (418, 472)], 0xE3FFF5)
    fold([(466, 430), (774, 776), (592, 244)], 0xFFFFFF)
    image.unlockFocus()
    let source = NSBitmapImageRep(data: image.tiffRepresentation!)!
    let output = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: output)
    NSGraphicsContext.current?.imageInterpolation = .high
    source.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    NSGraphicsContext.restoreGraphicsState()
    return output.representation(using: .png, properties: [:])!
}

func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

extension NSAffineTransform {
    func performScale(_ factor: CGFloat) {
        scale(by: factor)
        concat()
    }
}

let folder = URL(fileURLWithPath: ".build/Tidyline.iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for multiple in 1...2 {
        let suffix = multiple == 2 ? "@2x" : ""
        let file = "icon_\(size)x\(size)\(suffix).png"
        try icon(size * multiple).write(to: folder.appending(path: file))
    }
}
