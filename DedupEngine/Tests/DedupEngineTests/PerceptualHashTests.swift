import XCTest
@testable import DedupEngine

final class PerceptualHashTests: XCTestCase {
    func testIdenticalImagesHaveZeroDistance() {
        let img = ImageFixtures.horizontalGradient()
        let a = DHash.compute(img)
        let b = DHash.compute(img)
        XCTAssertEqual(a.hammingDistance(to: b), 0)
        XCTAssertEqual(a.value, b.value)
    }

    func testClearlyDifferentImagesHaveLargeDistance() {
        // dHash compares adjacent horizontal pixel pairs. A left-to-right ramp
        // makes every pixel darker than its right neighbor (all-zero bits); the
        // reversed ramp makes every pixel brighter than its right neighbor
        // (all-one bits). The two therefore differ in essentially every bit.
        let gradient = DHash.compute(ImageFixtures.horizontalGradient(width: 32, height: 32))
        let reversed = DHash.compute(ImageFixtures.reverseHorizontalGradient(width: 32, height: 32))
        XCTAssertGreaterThan(gradient.hammingDistance(to: reversed), 20)
    }

    func testHammingDistanceSelfIsZero() {
        let h = PerceptualHash(value: 0xDEAD_BEEF_1234_5678)
        XCTAssertEqual(h.hammingDistance(to: h), 0)
    }

    func testHammingDistanceIsSymmetric() {
        let a = PerceptualHash(value: 0x0000_0000_FFFF_FFFF)
        let b = PerceptualHash(value: 0x1234_5678_9ABC_DEF0)
        XCTAssertEqual(a.hammingDistance(to: b), b.hammingDistance(to: a))
    }

    func testHammingDistanceCountsDifferingBits() {
        let a = PerceptualHash(value: 0b0000)
        let b = PerceptualHash(value: 0b1011)
        XCTAssertEqual(a.hammingDistance(to: b), 3)
    }

    func testDistanceGrowsMonotonicallyWithIncreasingPerturbation() {
        let base = ImageFixtures.checkerboard(width: 32, height: 32)
        let baseHash = DHash.compute(base)

        var lastDistance = -1
        // Increasing noise amplitude should not decrease the distance from base.
        for amplitude in [0, 20, 60, 120, 200] {
            let perturbed = ImageFixtures.perturbed(base, amplitude: amplitude, seed: 42)
            let d = baseHash.hammingDistance(to: DHash.compute(perturbed))
            XCTAssertGreaterThanOrEqual(d, lastDistance,
                "distance should not shrink as perturbation grows (amplitude \(amplitude))")
            lastDistance = d
        }
        // The strongest perturbation should have moved the hash meaningfully.
        XCTAssertGreaterThan(lastDistance, 0)
    }

    func testHorizontalShiftIncreasesDistance() {
        let base = ImageFixtures.sharpEdge(width: 32, height: 32)
        let baseHash = DHash.compute(base)
        let d0 = baseHash.hammingDistance(to: DHash.compute(ImageFixtures.shifted(base, dx: 0)))
        let dShift = baseHash.hammingDistance(to: DHash.compute(ImageFixtures.shifted(base, dx: 16)))
        XCTAssertEqual(d0, 0)
        XCTAssertGreaterThan(dShift, d0)
    }
}
