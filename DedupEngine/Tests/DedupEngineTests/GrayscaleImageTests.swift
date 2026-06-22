import XCTest
@testable import DedupEngine

final class GrayscaleImageTests: XCTestCase {
    func testResizeProducesRequestedDimensions() {
        let img = ImageFixtures.horizontalGradient(width: 20, height: 12)
        let small = img.resized(toWidth: 9, height: 8)
        XCTAssertEqual(small.width, 9)
        XCTAssertEqual(small.height, 8)
        XCTAssertEqual(small.pixels.count, 9 * 8)
    }

    func testResizeIdentityWhenSameSize() {
        let img = ImageFixtures.checkerboard(width: 10, height: 10)
        let same = img.resized(toWidth: 10, height: 10)
        XCTAssertEqual(same, img)
    }

    func testResizeOfSolidImagePreservesValue() {
        let img = ImageFixtures.solid(123, width: 32, height: 32)
        let small = img.resized(toWidth: 4, height: 4)
        for v in small.pixels {
            XCTAssertEqual(v, 123)
        }
    }

    func testResizeAveragesGradientSanely() {
        // Downscaling a horizontal gradient should keep left darker than right.
        let img = ImageFixtures.horizontalGradient(width: 64, height: 8)
        let small = img.resized(toWidth: 8, height: 4)
        let leftmost = small.pixel(x: 0, y: 0)
        let rightmost = small.pixel(x: small.width - 1, y: 0)
        XCTAssertLessThan(leftmost, rightmost)
        // Values should be monotonically non-decreasing across a row.
        for x in 1..<small.width {
            XCTAssertGreaterThanOrEqual(small.pixel(x: x, y: 0), small.pixel(x: x - 1, y: 0))
        }
    }

    func testPixelAccessor() {
        let px: [UInt8] = [10, 20, 30, 40, 50, 60]
        let img = GrayscaleImage(width: 3, height: 2, pixels: px)
        XCTAssertEqual(img.pixel(x: 0, y: 0), 10)
        XCTAssertEqual(img.pixel(x: 2, y: 0), 30)
        XCTAssertEqual(img.pixel(x: 0, y: 1), 40)
        XCTAssertEqual(img.pixel(x: 2, y: 1), 60)
    }
}
