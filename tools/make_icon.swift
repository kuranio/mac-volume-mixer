// Dibuja el icono: swift tools/make_icon.swift <carpeta.iconset>
import AppKit

let folder = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
for (points, scale) in [16, 32, 128, 256, 512].flatMap({ size in [(size, 1), (size, 2)] }) {
    let pixels = points * scale, unit = CGFloat(pixels) / 1024
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                  bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: NSRect(x: x * unit, y: y * unit, width: w * unit, height: h * unit), xRadius: r * unit, yRadius: r * unit).fill()
    }
    box(100, 100, 824, 824, 185, NSColor(red: 0.12, green: 0.13, blue: 0.15, alpha: 1))
    let faders: [(CGFloat, NSColor)] = [(0.8, .systemGreen), (0.35, .systemOrange), (0.6, .systemBlue)]
    for (index, fader) in faders.enumerated() {
        let y = 660 - CGFloat(index) * 210
        box(220, y, 584, 130, 40, NSColor(white: 1, alpha: 0.12))
        box(220, y, 60 + 524 * fader.0, 130, 40, fader.1)
        box(220 + 524 * fader.0, y + 22, 34, 86, 17, .white)
    }
    let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: folder + "/" + name))
}
