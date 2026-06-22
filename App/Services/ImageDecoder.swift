import Foundation
import CoreGraphics
import DedupEngine

/// Bridges Core Graphics images into the engine's platform-agnostic
/// `GrayscaleImage`. Kept tiny and dependency-light so it can run in any context.
enum ImageDecoder {
    /// Renders a `CGImage` into an 8-bit grayscale buffer at (at most) the given
    /// max dimension. Uses a single-channel gray context so decode + luminance
    /// conversion happen in one pass.
    static func grayscale(from cgImage: CGImage, maxDimension: Int) -> GrayscaleImage? {
        let srcW = cgImage.width
        let srcH = cgImage.height
        guard srcW > 0, srcH > 0 else { return nil }

        let scale = min(1.0, Double(maxDimension) / Double(max(srcW, srcH)))
        let w = max(1, Int((Double(srcW) * scale).rounded()))
        let h = max(1, Int((Double(srcH) * scale).rounded()))

        var pixels = [UInt8](repeating: 0, count: w * h)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: &pixels,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }

        ctx.interpolationQuality = .medium
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
        return GrayscaleImage(width: w, height: h, pixels: pixels)
    }
}
