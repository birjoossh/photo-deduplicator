import XCTest
@testable import Reclaim
import DedupEngine

/// Verifies CF-001: buildDuplicateGroups emits .exactDuplicate when feature-print
/// closeness >= Thresholds.exactDuplicateMin, and .nearDuplicate otherwise.
/// Requirements: REQ-041; TDS-037, TDS-069, TDS-070, TDS-071.
final class GroupTypeClassificationTests: XCTestCase {

    // MARK: - Helpers

    private func makeEngine(distance: Float) -> AnalysisEngine {
        let images: [String: GrayscaleImage] = [
            "a": Fixtures.gradient(),
            "b": Fixtures.gradient()  // identical hash → Stage-1 cluster forms
        ]
        let loader = StubThumbnailLoader(images)
        let printer = FixedDistanceFeaturePrinter(distance: distance)
        return AnalysisEngine(thumbnailLoader: loader, featurePrinter: printer)
    }

    private func makeAssets() -> [AssetSummary] {
        [
            Fixtures.asset("a", secondsAfterEpoch: 0),
            Fixtures.asset("b", secondsAfterEpoch: 5)
        ]
    }

    // MARK: - CF-001 Tests

    /// CF-001: When feature-print distance = 0.0 (closeness = 1.0 >= exactDuplicateMin 0.985),
    /// buildDuplicateGroups must emit .exactDuplicate. (TDS-071)
    func testExactDuplicateEmittedWhenClosenessAtThreshold() async {
        // distance = 0.0 → closeness = 1.0, which is >= Thresholds.exactDuplicateMin (0.985)
        let engine = makeEngine(distance: 0.0)
        let result = await engine.scan(assets: makeAssets())
        let dups = result.groups(in: .duplicates)

        XCTAssertFalse(dups.isEmpty, "Expected at least one duplicate group")
        XCTAssertEqual(
            dups.first?.groupType, .exactDuplicate,
            "closeness 1.0 >= exactDuplicateMin (0.985) must emit .exactDuplicate (CF-001, TDS-071)"
        )
    }

    /// CF-001: When feature-print distance = 0.05 (closeness = 0.95), which is below
    /// exactDuplicateMin (0.985) but above clusterLinkMin (0.88), buildDuplicateGroups
    /// must emit .nearDuplicate. (TDS-071)
    func testNearDuplicateEmittedWhenClosenessBelow() async {
        // distance = 0.05 → closeness = 0.95
        // 0.95 < Thresholds.exactDuplicateMin (0.985) → nearDuplicate
        // 0.95 >= Thresholds.clusterLinkMin (0.88) → pair is linked (not dropped)
        let engine = makeEngine(distance: 0.05)
        let result = await engine.scan(assets: makeAssets())
        let dups = result.groups(in: .duplicates)

        XCTAssertFalse(dups.isEmpty, "Expected at least one duplicate group")
        XCTAssertEqual(
            dups.first?.groupType, .nearDuplicate,
            "closeness 0.95 < exactDuplicateMin (0.985) must emit .nearDuplicate (CF-001, TDS-071)"
        )
    }

    /// FINDING-001: When a Stage-1 cluster splits into two subclusters during Stage-2,
    /// each subcluster must receive only its own pair confidences, not the full cluster's.
    /// Subcluster-A has closeness 1.0 (exactDuplicate); subcluster-B has closeness 0.95
    /// (nearDuplicate). After the per-subcluster scoping fix, subcluster-B must be tagged
    /// .nearDuplicate rather than inheriting subcluster-A's high closeness.
    /// Requirements: REQ-041; TDS-037, TDS-069, TDS-071; M3 plan Risk 1 mitigation.
    func testNearDuplicateSubclusterNotContaminatedByExactDuplicateSibling() async {
        // Four assets, all with identical gradients (dHash = 0) so they form one Stage-1 cluster.
        // Stage-2 distances:
        //   "a"↔"b" → distance 0.0  (closeness 1.0  ≥ exactDuplicateMin 0.985) → subcluster-A
        //   "c"↔"d" → distance 0.05 (closeness 0.95 < exactDuplicateMin 0.985,
        //                             ≥ clusterLinkMin 0.88)                    → subcluster-B
        //   cross-pairs ("a"↔"c", "a"↔"d", "b"↔"c", "b"↔"d") → distance 1.0
        //                (closeness 0.0 < clusterLinkMin 0.88) → NOT linked
        // Result: Stage-2 splits the single Stage-1 cluster into two disjoint subclusters.
        let images: [String: GrayscaleImage] = [
            "a": Fixtures.gradient(),
            "b": Fixtures.gradient(),
            "c": Fixtures.gradient(),
            "d": Fixtures.gradient()
        ]
        let loader = StubThumbnailLoader(images)

        // Build the exact-distance map. Cross-cluster pairs get distance 1.0 so the
        // union-find does not link subcluster-A to subcluster-B.
        let printer = PairDistanceMapFeaturePrinter(distanceMap: [
            "a:b": 0.00,   // exact duplicate pair
            "c:d": 0.05,   // near duplicate pair
            "a:c": 1.00,   // cross — not linked
            "a:d": 1.00,   // cross — not linked
            "b:c": 1.00,   // cross — not linked
            "b:d": 1.00    // cross — not linked
        ])

        let assets = [
            Fixtures.asset("a", secondsAfterEpoch: 0),
            Fixtures.asset("b", secondsAfterEpoch: 1),
            Fixtures.asset("c", secondsAfterEpoch: 2),
            Fixtures.asset("d", secondsAfterEpoch: 3)
        ]

        let engine = AnalysisEngine(thumbnailLoader: loader, featurePrinter: printer)
        let result = await engine.scan(assets: assets)
        let dups = result.groups(in: .duplicates)

        XCTAssertEqual(dups.count, 2, "Expected exactly two duplicate groups (one per subcluster)")

        // Locate each subcluster group by its member IDs.
        let groupA = dups.first { g in g.members.map(\.id).contains("a") }
        let groupB = dups.first { g in g.members.map(\.id).contains("c") }

        XCTAssertNotNil(groupA, "Subcluster-A (assets a,b) must produce a group")
        XCTAssertNotNil(groupB, "Subcluster-B (assets c,d) must produce a group")

        XCTAssertEqual(
            groupA?.groupType, .exactDuplicate,
            "Subcluster-A closeness 1.0 >= exactDuplicateMin must be .exactDuplicate (CF-001, TDS-071)"
        )
        XCTAssertEqual(
            groupB?.groupType, .nearDuplicate,
            "Subcluster-B closeness 0.95 < exactDuplicateMin must be .nearDuplicate — " +
            "must NOT inherit subcluster-A's high closeness (FINDING-001 fix, CF-001, TDS-071)"
        )
    }

    /// CF-001: When no featurePrinter is set (Stage-2 disabled), pairConfidences is empty,
    /// maxCloseness = 0.0, and the group type must default to .nearDuplicate. (TDS-071)
    func testNearDuplicateWhenNoFeaturePrinterPresent() async {
        let images: [String: GrayscaleImage] = [
            "a": Fixtures.gradient(),
            "b": Fixtures.gradient()
        ]
        let loader = StubThumbnailLoader(images)
        // No featurePrinter — Stage-2 disabled; pairConfidences will be []
        let engine = AnalysisEngine(thumbnailLoader: loader)
        let result = await engine.scan(assets: makeAssets())
        let dups = result.groups(in: .duplicates)

        XCTAssertFalse(dups.isEmpty, "Expected at least one duplicate group in dHash-only mode")
        XCTAssertEqual(
            dups.first?.groupType, .nearDuplicate,
            "Without Stage-2, pairConfidences=[] → maxCloseness=0 → .nearDuplicate (CF-001)"
        )
    }
}
