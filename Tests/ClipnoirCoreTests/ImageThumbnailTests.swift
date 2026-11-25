import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import ClipnoirCore

private func decodedThumbnail(_ data: Data?) throws -> CGImage {
    guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil),
          CGImageSourceGetType(source) == "public.png" as CFString,
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw HistoryStoreError.invalidItem }
    return image
}

@Test func imageThumbnailFitsWideAndTallImagesWithoutUpscaling() throws {
    let wide = try decodedThumbnail(ImageThumbnail.make(from: encodedImage("public.png", width: 360, height: 120)))
    let tall = try decodedThumbnail(ImageThumbnail.make(from: encodedImage("public.png", width: 120, height: 440)))
    let small = try decodedThumbnail(ImageThumbnail.make(from: encodedImage("public.png", width: 12, height: 8)))
    #expect(wide.width == 72 && wide.height == 24)
    #expect(tall.width == 12 && tall.height == 44)
    #expect(small.width == 12 && small.height == 8)
}

@Test func imageThumbnailPreservesAlphaAndRejectsInvalidData() throws {
    let png = try encodedImage("public.png", width: 240, height: 80, alpha: true)
    let image = try decodedThumbnail(ImageThumbnail.make(from: png))
    var pixel = [UInt8](repeating: 0, count: 4)
    let alpha = try pixel.withUnsafeMutableBytes { bytes in
        let context = try #require(CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
            bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return bytes[3]
    }
    #expect((126...128).contains(alpha))
    expectSafe(ImageThumbnail.make(from: Data([1, 2, 3])) == nil)
}

@Test func pngThumbnailAppliesOrientation() throws {
    let data = try encodedImage("public.png", width: 440, height: 120, orientation: 6)
    let image = try decodedThumbnail(ImageThumbnail.make(from: data))
    #expect(image.width == 12 && image.height == 44)
}
