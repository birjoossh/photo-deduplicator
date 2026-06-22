import Foundation
@testable import DedupEngine

/// Deterministic synthetic `GrayscaleImage` builders for tests.
enum ImageFixtures {
    static func solid(_ value: UInt8, width: Int = 16, height: Int = 16) -> GrayscaleImage {
        GrayscaleImage(width: width, height: height,
                       pixels: [UInt8](repeating: value, count: width * height))
    }

    /// Left-to-right brightness ramp (column-dependent).
    static func horizontalGradient(width: Int = 16, height: Int = 16) -> GrayscaleImage {
        var px = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                let v = width > 1 ? (x * 255) / (width - 1) : 0
                px[y * width + x] = UInt8(v)
            }
        }
        return GrayscaleImage(width: width, height: height, pixels: px)
    }

    /// Right-to-left brightness ramp: the horizontal inverse of `horizontalGradient`.
    static func reverseHorizontalGradient(width: Int = 16, height: Int = 16) -> GrayscaleImage {
        var px = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                let v = width > 1 ? ((width - 1 - x) * 255) / (width - 1) : 0
                px[y * width + x] = UInt8(v)
            }
        }
        return GrayscaleImage(width: width, height: height, pixels: px)
    }

    /// Top-to-bottom brightness ramp (row-dependent).
    static func verticalGradient(width: Int = 16, height: Int = 16) -> GrayscaleImage {
        var px = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            let v = height > 1 ? (y * 255) / (height - 1) : 0
            for x in 0..<width {
                px[y * width + x] = UInt8(v)
            }
        }
        return GrayscaleImage(width: width, height: height, pixels: px)
    }

    /// Single-pixel checkerboard: maximal high-frequency content (very sharp).
    static func checkerboard(width: Int = 16, height: Int = 16) -> GrayscaleImage {
        var px = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                px[y * width + x] = (x + y) % 2 == 0 ? 255 : 0
            }
        }
        return GrayscaleImage(width: width, height: height, pixels: px)
    }

    /// Two solid halves split vertically: one hard edge in the middle.
    static func sharpEdge(width: Int = 16, height: Int = 16) -> GrayscaleImage {
        var px = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                px[y * width + x] = x < width / 2 ? 0 : 255
            }
        }
        return GrayscaleImage(width: width, height: height, pixels: px)
    }

    /// A smooth low-frequency gradient: stands in for a blurred image.
    static func blurred(width: Int = 16, height: Int = 16) -> GrayscaleImage {
        horizontalGradient(width: width, height: height)
    }

    /// Deterministic pseudo-random noise added on top of a base image, clamped.
    /// `seed` makes runs reproducible; `amplitude` controls perturbation.
    static func perturbed(_ base: GrayscaleImage, amplitude: Int, seed: UInt64) -> GrayscaleImage {
        var state = seed &+ 0x9E3779B97F4A7C15
        func next() -> Int {
            // xorshift64
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return Int(state % 1000)
        }
        var px = base.pixels
        for i in px.indices {
            let delta = (next() % (2 * amplitude + 1)) - amplitude
            let v = Int(px[i]) + delta
            px[i] = UInt8(max(0, min(255, v)))
        }
        return GrayscaleImage(width: base.width, height: base.height, pixels: px)
    }

    /// Shift the image horizontally by `dx` columns (wraps), creating structural change.
    static func shifted(_ base: GrayscaleImage, dx: Int) -> GrayscaleImage {
        let w = base.width, h = base.height
        var px = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let sx = ((x - dx) % w + w) % w
                px[y * w + x] = base.pixel(x: sx, y: y)
            }
        }
        return GrayscaleImage(width: w, height: h, pixels: px)
    }
}
