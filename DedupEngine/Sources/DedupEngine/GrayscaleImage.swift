import Foundation

/// A platform-agnostic 8-bit grayscale image buffer.
///
/// The detection engine operates purely on this type so it carries no
/// dependency on UIKit / PhotoKit / Core Graphics and stays unit-testable on
/// any platform. The iOS layer is responsible for turning a `PHAsset` thumbnail
/// into a `GrayscaleImage` (see the app's `ImageDecoder`).
public struct GrayscaleImage: Sendable, Equatable {
    public let width: Int
    public let height: Int
    /// Row-major luminance values, length == width * height.
    public let pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(pixels.count == width * height, "pixel count must equal width * height")
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    @inline(__always)
    public func pixel(x: Int, y: Int) -> UInt8 {
        pixels[y * width + x]
    }

    /// Box-filter downscale to an exact target size. Adequate for perceptual
    /// hashing and quality heuristics, which only need coarse structure.
    public func resized(toWidth targetW: Int, height targetH: Int) -> GrayscaleImage {
        precondition(targetW > 0 && targetH > 0)
        if targetW == width && targetH == height { return self }

        var out = [UInt8](repeating: 0, count: targetW * targetH)
        for ty in 0..<targetH {
            // Source row span for this destination row.
            let sy0 = ty * height / targetH
            let sy1 = max(sy0 + 1, (ty + 1) * height / targetH)
            for tx in 0..<targetW {
                let sx0 = tx * width / targetW
                let sx1 = max(sx0 + 1, (tx + 1) * width / targetW)
                var sum = 0
                var count = 0
                for sy in sy0..<sy1 {
                    let rowBase = sy * width
                    for sx in sx0..<sx1 {
                        sum += Int(pixels[rowBase + sx])
                        count += 1
                    }
                }
                out[ty * targetW + tx] = UInt8(sum / max(count, 1))
            }
        }
        return GrayscaleImage(width: targetW, height: targetH, pixels: out)
    }
}
