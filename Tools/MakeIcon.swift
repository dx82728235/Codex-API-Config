import AppKit

guard CommandLine.arguments.count == 2 else {
    fputs("usage: MakeIcon.swift output.png\n", stderr)
    exit(2)
}

let size = 1024
let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size,
    pixelsHigh: size,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!
let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = graphics
graphics.imageInterpolation = .high

let bounds = CGRect(x: 0, y: 0, width: size, height: size)
let tile = NSBezierPath(roundedRect: bounds.insetBy(dx: 18, dy: 18), xRadius: 226, yRadius: 226)
let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 0.34, green: 0.42, blue: 0.98, alpha: 1),
    NSColor(calibratedRed: 0.20, green: 0.24, blue: 0.75, alpha: 1),
    NSColor(calibratedRed: 0.12, green: 0.15, blue: 0.48, alpha: 1)
])!
gradient.draw(in: tile, angle: 45)

func line(_ points: [CGPoint], width: CGFloat = 42) {
    let path = NSBezierPath()
    path.lineWidth = width
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    path.move(to: points[0])
    for point in points.dropFirst() { path.line(to: point) }
    path.stroke()
}

func arrow(from start: CGPoint, to end: CGPoint, pointsLeft: Bool, width: CGFloat = 42) {
    line([start, end], width: width)
    let direction: CGFloat = pointsLeft ? -1 : 1
    let head = NSBezierPath()
    head.lineWidth = width
    head.lineCapStyle = .round
    head.lineJoinStyle = .round
    head.move(to: end)
    head.line(to: CGPoint(x: end.x - direction * 78, y: end.y + 62))
    head.move(to: end)
    head.line(to: CGPoint(x: end.x - direction * 78, y: end.y - 62))
    head.stroke()
}

NSColor.white.setStroke()
NSColor.white.setFill()
line([CGPoint(x: 456, y: 328), CGPoint(x: 456, y: 696)], width: 42)
line([CGPoint(x: 286, y: 710), CGPoint(x: 374, y: 710), CGPoint(x: 456, y: 654)], width: 34)
line([CGPoint(x: 286, y: 512), CGPoint(x: 456, y: 512)], width: 34)
line([CGPoint(x: 286, y: 314), CGPoint(x: 374, y: 314), CGPoint(x: 456, y: 370)], width: 34)
arrow(from: CGPoint(x: 456, y: 654), to: CGPoint(x: 740, y: 654), pointsLeft: false)
arrow(from: CGPoint(x: 740, y: 370), to: CGPoint(x: 456, y: 370), pointsLeft: true)

for y: CGFloat in [710, 512, 314] {
    NSBezierPath(ovalIn: CGRect(x: 226, y: y - 48, width: 96, height: 96)).fill()
}

NSGraphicsContext.restoreGraphicsState()
let output = URL(fileURLWithPath: CommandLine.arguments[1])
try bitmap.representation(using: .png, properties: [:])!.write(to: output, options: .atomic)
