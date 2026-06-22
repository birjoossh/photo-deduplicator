import Foundation

/// A 64-bit perceptual hash (dHash) of an image, robust to mild edits,
/// re-compression, and resolution changes.
public struct PerceptualHash: Hashable, Sendable, CustomStringConvertible {
    public let value: UInt64

    public init(value: UInt64) {
        self.value = value
    }

    /// Number of differing bits between two hashes. 0 == visually identical.
    @inline(__always)
    public func hammingDistance(to other: PerceptualHash) -> Int {
        (value ^ other.value).nonzeroBitCount
    }

    public var description: String { String(value, radix: 16) }
}

public enum DHash {
    /// Computes a dHash: downscale to 9x8, then for each row emit a bit per
    /// adjacent horizontal pixel pair (left brighter than right). 8 rows * 8
    /// comparisons = 64 bits. Gradient-based, so it ignores absolute brightness.
    public static func compute(_ image: GrayscaleImage) -> PerceptualHash {
        let small = image.resized(toWidth: 9, height: 8)
        var hash: UInt64 = 0
        var bit = 0
        for y in 0..<8 {
            for x in 0..<8 {
                let left = small.pixel(x: x, y: y)
                let right = small.pixel(x: x + 1, y: y)
                if left > right {
                    hash |= (UInt64(1) << UInt64(bit))
                }
                bit += 1
            }
        }
        return PerceptualHash(value: hash)
    }
}
