import XCTest
@testable import DedupEngine

final class ClusteringTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_700_000_000)

    private func fp(_ id: String, _ value: UInt64, offset: TimeInterval, burst: String? = nil) -> AssetFingerprint {
        AssetFingerprint(id: id, hash: PerceptualHash(value: value),
                         creationDate: base.addingTimeInterval(offset), burstID: burst)
    }

    /// Find the group containing a given id, if any.
    private func group(containing id: String, in groups: [[String]]) -> [String]? {
        groups.first { $0.contains(id) }
    }

    func testNearIdenticalWithinWindowGroup() {
        let a = fp("a", 0x0000_0000_0000_0000, offset: 0)
        // 3 differing bits -> within hammingThreshold (10).
        let b = fp("b", 0x0000_0000_0000_0007, offset: 5)
        let groups = DuplicateClusterer.cluster([a, b])
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(Set(groups[0]), ["a", "b"])
    }

    func testDistinctHashesStaySeparate() {
        let a = fp("a", 0x0000_0000_0000_0000, offset: 0)
        // 32 differing bits -> well beyond threshold.
        let b = fp("b", 0x0000_0000_FFFF_FFFF, offset: 5)
        let groups = DuplicateClusterer.cluster([a, b])
        XCTAssertTrue(groups.isEmpty, "non-similar singletons must not form a cluster")
    }

    func testBurstGroupsEvenWhenHashesDiffer() {
        // Very different hashes but a shared burst id forces grouping.
        let a = fp("a", 0x0000_0000_0000_0000, offset: 0, burst: "burst-1")
        let b = fp("b", 0xFFFF_FFFF_FFFF_FFFF, offset: 2, burst: "burst-1")
        let groups = DuplicateClusterer.cluster([a, b])
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(Set(groups[0]), ["a", "b"])
    }

    func testBeyondTimeWindowDoesNotGroupDespiteSimilarHash() {
        let a = fp("a", 0x0000_0000_0000_0000, offset: 0)
        // Identical hash but beyond the time window (now 120 s per thresholds-v1.json).
        // Use timeWindow + 1 so the test stays correct regardless of future threshold changes.
        let b = fp("b", 0x0000_0000_0000_0000, offset: Thresholds.timeWindow + 1)
        let groups = DuplicateClusterer.cluster([a, b])
        XCTAssertTrue(groups.isEmpty)
    }

    func testSingletonsExcluded() {
        let a = fp("a", 0x0000_0000_0000_0000, offset: 0)
        let b = fp("b", 0x0000_0000_0000_0001, offset: 5)  // pairs with a
        let lonely = fp("c", 0xAAAA_AAAA_AAAA_AAAA, offset: 10) // matches nobody
        let groups = DuplicateClusterer.cluster([a, b, lonely])
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(Set(groups[0]), ["a", "b"])
        XCTAssertNil(group(containing: "c", in: groups))
    }

    func testTransitiveChainGroupsTogether() {
        // a~b, b~c by hamming but a and c are within threshold transitively via union-find.
        let a = fp("a", 0x0000_0000_0000_0000, offset: 0)
        let b = fp("b", 0x0000_0000_0000_000F, offset: 5)  // 4 bits from a
        let c = fp("c", 0x0000_0000_0000_00FF, offset: 10) // 4 bits from b
        let groups = DuplicateClusterer.cluster([a, b, c])
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(Set(groups[0]), ["a", "b", "c"])
    }

    func testTwoSeparateClusters() {
        let a = fp("a", 0x0000_0000_0000_0000, offset: 0)
        let b = fp("b", 0x0000_0000_0000_0003, offset: 2)
        let c = fp("c", 0xFFFF_FFFF_FFFF_FFFF, offset: 4)
        let d = fp("d", 0xFFFF_FFFF_FFFF_FFFC, offset: 6)
        let groups = DuplicateClusterer.cluster([a, b, c, d])
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(Set(group(containing: "a", in: groups)!), ["a", "b"])
        XCTAssertEqual(Set(group(containing: "c", in: groups)!), ["c", "d"])
    }

    func testEmptyAndSingleInputReturnNoGroups() {
        XCTAssertTrue(DuplicateClusterer.cluster([]).isEmpty)
        XCTAssertTrue(DuplicateClusterer.cluster([fp("a", 0, offset: 0)]).isEmpty)
    }

    func testDefaultsReferenceThresholds() {
        // Document/verify the wiring: a pair just over the default window must not group.
        let a = fp("a", 0, offset: 0)
        let b = fp("b", 0, offset: Thresholds.timeWindow + 1)
        XCTAssertTrue(DuplicateClusterer.cluster([a, b]).isEmpty)
        // And within the window they do.
        let c = fp("c", 0, offset: Thresholds.timeWindow - 1)
        let withinGroups = DuplicateClusterer.cluster([a, c])
        XCTAssertEqual(withinGroups.count, 1)
    }
}
