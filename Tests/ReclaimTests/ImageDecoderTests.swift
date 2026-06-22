import XCTest
import CoreGraphics
@testable import Reclaim
import DedupEngine

final class ImageDecoderTests: XCTestCase {
    /// Builds an RGB CGImage with a left→right brightness ramp.
    private func makeCGImage(width: Int, height: Int) -> CGImage {
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        for x in 0..<width {
            let v = CGFloat(x) / CGFloat(max(1, width - 1))
            ctx.setFillColor(red: v, green: v, blue: v, alpha: 1)
            ctx.fill(CGRect(x: x, y: 0, width: 1, height: height))
        }
        return ctx.makeImage()!
    }

    func testDownscalesToMaxDimension() {
        let cg = makeCGImage(width: 800, height: 400)
        let gray = ImageDecoder.grayscale(from: cg, maxDimension: 100)
        XCTAssertNotNil(gray)
        XCTAssertEqual(gray?.width, 100)
        XCTAssertEqual(gray?.height, 50)
    }

    func testProducesMonotonicGrayscaleRamp() throws {
        let cg = makeCGImage(width: 256, height: 16)
        let gray = try XCTUnwrap(ImageDecoder.grayscale(from: cg, maxDimension: 64))
        // Left edge dark, right edge bright.
        let left = gray.pixel(x: 0, y: gray.height / 2)
        let right = gray.pixel(x: gray.width - 1, y: gray.height / 2)
        XCTAssertLessThan(left, right)
    }

    func testDecodedImageFeedsDHash() throws {
        let cg = makeCGImage(width: 200, height: 200)
        let gray = try XCTUnwrap(ImageDecoder.grayscale(from: cg, maxDimension: 64))
        let hash = DHash.compute(gray)
        // Identical decode → identical hash → distance 0.
        let gray2 = try XCTUnwrap(ImageDecoder.grayscale(from: cg, maxDimension: 64))
        XCTAssertEqual(hash.hammingDistance(to: DHash.compute(gray2)), 0)
    }
}
