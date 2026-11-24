import AppKit

// Usage: swift background.swift <output.png> <scale: 1 or 2>
let arguments = CommandLine.arguments
guard arguments.count == 3, let scale = Int(arguments[2]), [1, 2].contains(scale) else {
    FileHandle.standardError.write(Data("Usage: background.swift <output.png> <scale: 1 or 2>\n".utf8))
    exit(1)
}

let width = 600
let height = 400
let canvas = NSRect(x: 0, y: 0, width: width, height: height)
let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: width * scale,
    pixelsHigh: height * scale,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!
bitmap.size = canvas.size

func neutral(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> NSColor {
    NSColor(srgbRed: red / 255, green: green / 255, blue: blue / 255, alpha: 1)
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
neutral(243, 245, 248).setFill() // neutral-1, light base
canvas.fill()

let centered = NSMutableParagraphStyle()
centered.alignment = .center
let title = NSAttributedString(string: "Drag Clipnoir to Applications", attributes: [
    .font: NSFont.systemFont(ofSize: 17, weight: .semibold),
    .foregroundColor: neutral(28, 30, 34), // neutral-9, light ink
    .paragraphStyle: centered,
])
title.draw(in: NSRect(x: 0, y: height - 64, width: width, height: 30))

// Finder measures the icon row 200 pt from the top. The bitmap draws from the bottom.
let arrow = NSBezierPath()
arrow.lineWidth = 3
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
arrow.move(to: NSPoint(x: 250, y: 200))
arrow.line(to: NSPoint(x: 350, y: 200))
arrow.move(to: NSPoint(x: 336, y: 212))
arrow.line(to: NSPoint(x: 350, y: 200))
arrow.line(to: NSPoint(x: 336, y: 188))
neutral(69, 78, 89).setStroke() // neutral-7, light muted
arrow.stroke()
NSGraphicsContext.restoreGraphicsState()

try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: arguments[1]))
