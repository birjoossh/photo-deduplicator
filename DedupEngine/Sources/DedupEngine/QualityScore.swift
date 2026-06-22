import Foundation

/// Best-shot quality scoring over `GrayscaleImage` thumbnails.
///
/// All functions are pure and platform-agnostic. The app passes the asset's
/// *true* pixel dimensions for the resolution component because `GrayscaleImage`
/// is typically a downscaled thumbnail and would otherwise understate the real
/// resolution.
public enum QualityScore {
    /// Variance of the discrete Laplacian over interior pixels.
    ///
    /// Uses the standard 3x3 Laplacian response `4*center - up - down - left -
    /// right`. A higher variance means stronger high-frequency content, i.e. a
    /// sharper, more in-focus image. A uniform or blurred image yields a low
    /// variance. Returns 0 for images too small to have an interior (width or
    /// height < 3).
    public static func laplacianVariance(_ image: GrayscaleImage) -> Double {
        let w = image.width
        let h = image.height
        guard w >= 3 && h >= 3 else { return 0 }

        var sum = 0.0
        var sumSq = 0.0
        var count = 0

        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                let center = Double(image.pixel(x: x, y: y))
                let up = Double(image.pixel(x: x, y: y - 1))
                let down = Double(image.pixel(x: x, y: y + 1))
                let left = Double(image.pixel(x: x - 1, y: y))
                let right = Double(image.pixel(x: x + 1, y: y))
                let lap = 4.0 * center - up - down - left - right
                sum += lap
                sumSq += lap * lap
                count += 1
            }
        }

        guard count > 0 else { return 0 }
        let mean = sum / Double(count)
        let variance = sumSq / Double(count) - mean * mean
        // Clamp tiny negatives from floating-point round-off.
        return max(0, variance)
    }

    /// The inputs needed to score a single candidate shot.
    public struct QualityInputs: Sendable {
        /// Sharpness measure (e.g. `laplacianVariance`); higher = sharper.
        public let sharpness: Double
        /// True pixel width of the asset (not the thumbnail width).
        public let pixelWidth: Int
        /// True pixel height of the asset (not the thumbnail height).
        public let pixelHeight: Int

        public init(sharpness: Double, pixelWidth: Int, pixelHeight: Int) {
            self.sharpness = sharpness
            self.pixelWidth = pixelWidth
            self.pixelHeight = pixelHeight
        }
    }

    /// Combine sharpness and resolution into a single comparable score.
    ///
    /// Weighting: sharpness dominates (weight 0.7) because focus is the strongest
    /// signal of a keeper, while resolution acts as a secondary tie-breaker
    /// (weight 0.3). Both terms are squashed through saturating, monotonically
    /// increasing transforms so neither can run away:
    ///   - sharpness: `s / (s + k)` with `k = 100`, mapping `[0, inf)` to `[0, 1)`.
    ///   - resolution: `log10(1 + megapixels) / log10(1 + refMP)` with a 12 MP
    ///     reference, also monotonic in pixel count.
    /// The result is in roughly `[0, 1]`; larger means a better keeper. Because
    /// both transforms are strictly increasing, for equal resolution the sharper
    /// image always scores higher, and for equal sharpness the higher-resolution
    /// image always scores higher.
    public static func score(_ inputs: QualityInputs) -> Double {
        let sharpnessWeight = 0.7
        let resolutionWeight = 0.3

        let k = 100.0
        let s = max(0, inputs.sharpness)
        let sharpnessTerm = s / (s + k)

        let megapixels = Double(max(0, inputs.pixelWidth) * max(0, inputs.pixelHeight)) / 1_000_000.0
        let referenceMP = 12.0
        let resolutionTerm = log10(1 + megapixels) / log10(1 + referenceMP)

        return sharpnessWeight * sharpnessTerm + resolutionWeight * resolutionTerm
    }

    /// Convenience: compute sharpness from the image then score.
    ///
    /// `pixelWidth`/`pixelHeight` should be the asset's true dimensions, since
    /// `image` is usually a downscaled thumbnail.
    public static func score(image: GrayscaleImage, pixelWidth: Int, pixelHeight: Int) -> Double {
        let sharpness = laplacianVariance(image)
        return score(QualityInputs(sharpness: sharpness, pixelWidth: pixelWidth, pixelHeight: pixelHeight))
    }

    /// Return the id of the highest-scoring item, or nil if empty.
    /// Stable on ties: the first item with the maximum score wins.
    public static func bestShot<ID>(_ items: [(id: ID, score: Double)]) -> ID? {
        var best: (id: ID, score: Double)?
        for item in items {
            if let current = best {
                if item.score > current.score {
                    best = item
                }
            } else {
                best = item
            }
        }
        return best?.id
    }
}
