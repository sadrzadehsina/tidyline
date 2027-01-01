import AppKit

// The Dock uses an inset tile. Chrome and the editor use the full square.
func render(_ image: NSImage, pixels: Int, inset: CGFloat = 0) -> Data {
    let output = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: output)
    NSGraphicsContext.current?.imageInterpolation = .high
    let bounds = NSRect(x: 0, y: 0, width: pixels, height: pixels)
    image.draw(in: bounds.insetBy(dx: inset, dy: inset))
    NSGraphicsContext.restoreGraphicsState()
    return output.representation(using: .png, properties: [:])!
}

let source = URL(fileURLWithPath: "Assets/Tidyline.svg")
let logo = NSImage(contentsOf: source)!
let folder = URL(fileURLWithPath: ".build/Tidyline.iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for multiple in 1...2 {
        let suffix = multiple == 2 ? "@2x" : ""
        let file = "icon_\(size)x\(size)\(suffix).png"
        let pixels = size * multiple
        let inset = (CGFloat(pixels) * 100 / 1024).rounded()
        try render(logo, pixels: pixels, inset: inset).write(to: folder.appending(path: file))
    }
}

// Use just the ribbon's silhouette so macOS can tint it for either menu bar appearance.
let document = try XMLDocument(contentsOf: source)
let root = document.rootElement()!
for rect in root.elements(forName: "rect") { rect.detach() }
root.attribute(forName: "viewBox")!.stringValue = "14 14 100 100"
let mark = NSImage(data: document.xmlData)!
let resources = URL(fileURLWithPath: CommandLine.arguments[1])
for scale in 1...2 {
    let suffix = scale == 2 ? "@2x.png" : ".png"
    try render(mark, pixels: 18 * scale).write(to: resources.appending(path: "TidylineMarkTemplate" + suffix))
    try render(logo, pixels: 20 * scale).write(to: resources.appending(path: "TidylineLogo" + suffix))
}
