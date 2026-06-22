import XCTest
@testable import DedupEngine

final class QualityScoreTests: XCTestCase {
    func testSharpImageHasHigherVarianceThanUniform() {
        let sharp = QualityScore.laplacianVariance(ImageFixtures.checkerboard(width: 32, height: 32))
        let uniform = QualityScore.laplacianVariance(ImageFixtures.solid(128, width: 32, height: 32))
        XCTAssertEqual(uniform, 0, accuracy: 1e-9)
        XCTAssertGreaterThan(sharp, uniform)
    }

    func testEdgeImageSharperThanSmoothGradient() {
        let edge = QualityScore.laplacianVariance(ImageFixtures.sharpEdge(width: 32, height: 32))
        let blurred = QualityScore.laplacianVariance(ImageFixtures.blurred(width: 32, height: 32))
        XCTAssertGreaterThan(edge, blurred)
    }

    func testTinyImagesReturnZeroVariance() {
        XCTAssertEqual(QualityScore.laplacianVariance(ImageFixtures.solid(0, width: 2, height: 2)), 0)
        XCTAssertEqual(QualityScore.laplacianVariance(ImageFixtures.checkerboard(width: 2, height: 5)), 0)
        XCTAssertEqual(QualityScore.laplacianVariance(ImageFixtures.checkerboard(width: 5, height: 1)), 0)
    }

    func testScoreRanksSharperHigherResAboveBlurryLowRes() {
        let sharpImg = ImageFixtures.checkerboard(width: 32, height: 32)
        let blurryImg = ImageFixtures.blurred(width: 32, height: 32)

        let good = QualityScore.score(image: sharpImg, pixelWidth: 4032, pixelHeight: 3024)   // ~12MP
        let bad = QualityScore.score(image: blurryImg, pixelWidth: 640, pixelHeight: 480)     // 0.3MP
        XCTAssertGreaterThan(good, bad)
    }

    func testScoreMonotonicInSharpnessAtFixedResolution() {
        let lo = QualityScore.score(QualityScore.QualityInputs(sharpness: 10, pixelWidth: 4000, pixelHeight: 3000))
        let hi = QualityScore.score(QualityScore.QualityInputs(sharpness: 500, pixelWidth: 4000, pixelHeight: 3000))
        XCTAssertGreaterThan(hi, lo)
    }

    func testScoreMonotonicInResolutionAtFixedSharpness() {
        let small = QualityScore.score(QualityScore.QualityInputs(sharpness: 200, pixelWidth: 640, pixelHeight: 480))
        let big = QualityScore.score(QualityScore.QualityInputs(sharpness: 200, pixelWidth: 4000, pixelHeight: 3000))
        XCTAssertGreaterThan(big, small)
    }

    func testBestShotReturnsMax() {
        let items = [("a", 0.1), ("b", 0.9), ("c", 0.5)].map { (id: $0.0, score: $0.1) }
        XCTAssertEqual(QualityScore.bestShot(items), "b")
    }

    func testBestShotEmptyReturnsNil() {
        let items: [(id: String, score: Double)] = []
        XCTAssertNil(QualityScore.bestShot(items))
    }

    func testBestShotStableOnTies() {
        let items = [("a", 0.5), ("b", 0.5), ("c", 0.5)].map { (id: $0.0, score: $0.1) }
        XCTAssertEqual(QualityScore.bestShot(items), "a", "first item must win on ties")
    }

    func testBestShotIntegratesWithScore() {
        let sharp = ImageFixtures.checkerboard(width: 32, height: 32)
        let blurry = ImageFixtures.blurred(width: 32, height: 32)
        let candidates = [
            (id: "sharp", score: QualityScore.score(image: sharp, pixelWidth: 4000, pixelHeight: 3000)),
            (id: "blurry", score: QualityScore.score(image: blurry, pixelWidth: 4000, pixelHeight: 3000)),
        ]
        XCTAssertEqual(QualityScore.bestShot(candidates), "sharp")
    }
}
