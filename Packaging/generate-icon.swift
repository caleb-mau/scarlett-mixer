import AppKit

// Original Scarlett Mixer icon, drawn with native macOS vector primitives.
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "/tmp/ScarlettMixer-icon.png"
guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
    isPlanar: false, colorSpaceName: .deviceRGB,
    bytesPerRow: 0, bitsPerPixel: 0
), let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
    fatalError("Unable to allocate Scarlett icon")
}
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context
context.imageInterpolation = .high
NSColor.clear.setFill()
NSRect(x: 0, y: 0, width: 1024, height: 1024).fill()
let background = NSBezierPath(
    roundedRect: NSRect(x: 45, y: 45, width: 934, height: 934),
    xRadius: 214, yRadius: 214
)
NSGradient(colors: [
    NSColor(srgbRed: 0.93, green: 0.18, blue: 0.27, alpha: 1),
    NSColor(srgbRed: 0.64, green: 0.08, blue: 0.16, alpha: 1)
])!.draw(in: background, angle: -60)
for (x, handleY) in [(300.0, 615.0), (512.0, 406.0), (724.0, 556.0)] {
    NSColor(white: 1, alpha: 0.78).setFill()
    NSBezierPath(roundedRect: NSRect(x: x - 15, y: 230, width: 30, height: 564),
                 xRadius: 15, yRadius: 15).fill()
    NSColor(white: 0, alpha: 0.14).setFill()
    NSBezierPath(roundedRect: NSRect(x: x - 94, y: handleY - 48,
                                     width: 188, height: 96),
                 xRadius: 32, yRadius: 32).fill()
    NSColor(white: 1, alpha: 0.97).setFill()
    NSBezierPath(roundedRect: NSRect(x: x - 88, y: handleY - 43,
                                     width: 176, height: 86),
                 xRadius: 27, yRadius: 27).fill()
}
context.flushGraphics()
NSGraphicsContext.restoreGraphicsState()
guard let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Cannot encode Scarlett icon")
}
try png.write(to: URL(fileURLWithPath: output), options: .atomic)
