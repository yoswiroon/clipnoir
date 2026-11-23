import AppKit
import Testing
@testable import Clipnoir

@Test @MainActor func statusGlyphAlphaAndOpticalSizes() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let kit = root.appendingPathComponent("design/logo/kit/menubar")
    let data = try ["clipnoir-menubar-18.png", "clipnoir-menubar-18@2x.png"].map {
        try Data(contentsOf: kit.appendingPathComponent($0))
    }
    let sources = try data.map { try #require(NSBitmapImageRep(data: $0)) }
    for (opacity, tint): (CGFloat, NSColor?) in [(1, nil), (0.4, nil), (1, .shareAmber), (0.4, .shareAmber)] {
        let image = try #require(StatusMenu.glyph(imageData: data, opacity: opacity, tint: tint))
        #expect(image.isTemplate == (tint == nil))
        #expect(image.size == NSSize(width: 18, height: 18))
        let reps = image.representations.compactMap { $0 as? NSBitmapImageRep }
        #expect(reps.count == 2)
        for (index, rep) in reps.enumerated() {
            let pixels = index == 0 ? 18 : 36
            #expect(rep.pixelsWide == pixels)
            #expect(rep.pixelsHigh == pixels)
            #expect(rep.size == NSSize(width: 18, height: 18))
            let original = try rawAlpha(sources[index])
            let alpha = try rawAlpha(rep)
            let peakAlpha = try #require(alpha.max())
            let maximum = Double(peakAlpha) / 255
            #expect(abs(maximum - Double(opacity)) < 0.01)
            #expect(original.contains(0))
            #expect(zip(original, alpha).allSatisfy { $0 != 0 || $1 == 0 })
            // Check the whole mask too, including antialiased edges, without NSColor conversion.
            #expect(zip(original, alpha).allSatisfy { abs(Double($1) - Double($0) * Double(opacity)) <= 1 })
            if let tint {
                let peak = try #require(alpha.firstIndex(of: peakAlpha))
                var pixel = [UInt](repeating: 0, count: rep.samplesPerPixel)
                rep.getPixel(&pixel, atX: peak % pixels, y: peak / pixels)
                let rgb = rep.bitmapFormat.contains(.alphaFirst) ? pixel.dropFirst() : pixel.dropLast()
                let scale = rep.bitmapFormat.contains(.alphaNonpremultiplied) ? 255.0 : Double(peakAlpha)
                let expected = [tint.redComponent, tint.greenComponent, tint.blueComponent].map { Double($0) * scale }
                #expect(zip(rgb, expected).allSatisfy { abs(Double($0) - $1) <= 1 })
            }
            print("glyph pixels=\(pixels) opacity=\(opacity) max_alpha=\(maximum)")
        }
    }
}

@MainActor
private func rawAlpha(_ rep: NSBitmapImageRep) throws -> [UInt] {
    try #require(rep.bitsPerSample == 8 && rep.samplesPerPixel == 4 && rep.hasAlpha)
    let alphaIndex = rep.bitmapFormat.contains(.alphaFirst) ? 0 : 3
    var pixel = [UInt](repeating: 0, count: rep.samplesPerPixel)
    var result: [UInt] = []
    for y in 0..<rep.pixelsHigh {
        for x in 0..<rep.pixelsWide {
            rep.getPixel(&pixel, atX: x, y: y)
            result.append(pixel[alphaIndex])
        }
    }
    return result
}
