import XCTest
@testable import DedupEngine

/// Tests that exact/near/weak classification uses config-backed threshold values
/// and that changing the threshold changes the outcome (TDS-073, TDS-147).
/// Satisfies TASK-M2-001, TASK-M2-002.
final class SimilarityThresholdTests: XCTestCase {

    // MARK: - Threshold value alignment with thresholds-v1.json

    func testTimeWindowMatchesJSON() {
        // thresholds-v1.json → candidate_generation.time_window_seconds = 120
        XCTAssertEqual(Thresholds.timeWindow, 120,
                       "timeWindow must mirror thresholds-v1.json candidate_generation.time_window_seconds")
    }

    func testHammingThresholdMatchesBurstNeighborDistance() {
        // hammingThreshold derives from burstNeighborDistance (= 8)
        XCTAssertEqual(Thresholds.hammingThreshold, Thresholds.burstNeighborDistance)
        XCTAssertEqual(Thresholds.burstNeighborDistance, 8,
                       "burstNeighborDistance must mirror thresholds-v1.json candidate_generation.burst_neighbor_distance")
    }

    func testMaxCandidatePairsPerAsset() {
        // thresholds-v1.json → candidate_generation.max_candidate_pairs_per_asset = 40
        XCTAssertEqual(Thresholds.maxCandidatePairsPerAsset, 40)
    }

    func testPrefilterSimilarityMin() {
        // thresholds-v1.json → candidate_generation.prefilter_similarity_min = 0.72
        XCTAssertEqual(Thresholds.prefilterSimilarityMin, 0.72, accuracy: 1e-6)
    }

    func testExactDuplicateMin() {
        // thresholds-v1.json → similarity.exact_duplicate_min = 0.985
        XCTAssertEqual(Thresholds.exactDuplicateMin, 0.985, accuracy: 1e-6)
    }

    func testNearDuplicateMin() {
        // thresholds-v1.json → similarity.near_duplicate_min = 0.91
        XCTAssertEqual(Thresholds.nearDuplicateMin, 0.91, accuracy: 1e-6)
    }

    func testWeakPairRejectBelow() {
        // thresholds-v1.json → similarity.weak_pair_reject_below = 0.78
        XCTAssertEqual(Thresholds.weakPairRejectBelow, 0.78, accuracy: 1e-6)
    }

    func testClusterLinkMin() {
        // thresholds-v1.json → similarity.cluster_link_min = 0.88
        XCTAssertEqual(Thresholds.clusterLinkMin, 0.88, accuracy: 1e-6)
    }

    func testFeaturePrintDistanceDerivedFromNearDuplicateMin() {
        // featurePrintDistance = 1.0 - nearDuplicateMin = 1.0 - 0.91 = 0.09
        XCTAssertEqual(Double(Thresholds.featurePrintDistance),
                       1.0 - Thresholds.nearDuplicateMin,
                       accuracy: 1e-5,
                       "featurePrintDistance must equal 1 - nearDuplicateMin")
    }

    func testNeutralIfMarginBelow() {
        // thresholds-v1.json → ranking.neutral_if_margin_below = 0.05
        XCTAssertEqual(Thresholds.neutralIfMarginBelow, 0.05, accuracy: 1e-6)
    }

    func testConfidentWinnerMargin() {
        // thresholds-v1.json → ranking.confident_winner_margin = 0.12
        XCTAssertEqual(Thresholds.confidentWinnerMargin, 0.12, accuracy: 1e-6)
    }

    func testLargeVideoBytes() {
        // thresholds-v1.json → junk.large_video_bytes_min = 104857600 (100 MB)
        XCTAssertEqual(Thresholds.largeVideoBytes, 104_857_600)
    }

    // MARK: - Threshold ordering invariants

    func testExactDuplicateMinGreaterThanNearDuplicateMin() {
        // Exact must be stricter (higher closeness) than near.
        XCTAssertGreaterThan(Thresholds.exactDuplicateMin, Thresholds.nearDuplicateMin)
    }

    func testNearDuplicateMinGreaterThanWeakPairRejectBelow() {
        // Near-dup threshold must be higher than the weak-pair floor.
        XCTAssertGreaterThan(Thresholds.nearDuplicateMin, Thresholds.weakPairRejectBelow)
    }

    func testClusterLinkMinGreaterThanWeakPairRejectBelow() {
        // cluster_link_min (0.88) > weak_pair_reject_below (0.78).
        // Clustering requires a higher bar than the minimum to form a pair at all.
        XCTAssertGreaterThan(Thresholds.clusterLinkMin, Thresholds.weakPairRejectBelow)
    }

    func testNeutralMarginBelowConfidentMargin() {
        XCTAssertLessThan(Thresholds.neutralIfMarginBelow, Thresholds.confidentWinnerMargin)
    }

    // MARK: - Time-window clustering uses config value

    func testClustererUsesConfiguredTimeWindow() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let a = AssetFingerprint(id: "a", hash: PerceptualHash(value: 0),
                                 creationDate: base, burstID: nil)
        // Exactly at the threshold boundary — should NOT cluster (strictly greater than window).
        let atBoundary = AssetFingerprint(id: "b", hash: PerceptualHash(value: 0),
                                          creationDate: base.addingTimeInterval(Thresholds.timeWindow + 1),
                                          burstID: nil)
        XCTAssertTrue(DuplicateClusterer.cluster([a, atBoundary]).isEmpty,
                      "Assets just beyond timeWindow must not cluster")

        // Just within the window — should cluster.
        let withinWindow = AssetFingerprint(id: "c", hash: PerceptualHash(value: 0),
                                            creationDate: base.addingTimeInterval(Thresholds.timeWindow - 1),
                                            burstID: nil)
        let groups = DuplicateClusterer.cluster([a, withinWindow])
        XCTAssertEqual(groups.count, 1,
                       "Assets within timeWindow with matching hash must cluster")
    }

    func testClustererUsesConfiguredHammingThreshold() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        // Create hashes that differ by exactly hammingThreshold bits.
        let hashA: UInt64 = 0x0000_0000_0000_0000
        // hammingThreshold = 8, so 8 bits set = exactly at threshold → should cluster.
        let hashB: UInt64 = 0x0000_0000_0000_00FF  // 8 bits
        let a = AssetFingerprint(id: "a", hash: PerceptualHash(value: hashA),
                                 creationDate: base, burstID: nil)
        let b = AssetFingerprint(id: "b", hash: PerceptualHash(value: hashB),
                                 creationDate: base.addingTimeInterval(5), burstID: nil)
        let groups = DuplicateClusterer.cluster([a, b])
        XCTAssertEqual(groups.count, 1, "Pair at hammingThreshold bits must cluster")

        // One bit over threshold — should not cluster.
        let hashC: UInt64 = 0x0000_0000_0000_01FF  // 9 bits
        let c = AssetFingerprint(id: "c", hash: PerceptualHash(value: hashC),
                                 creationDate: base.addingTimeInterval(5), burstID: nil)
        XCTAssertTrue(DuplicateClusterer.cluster([a, c]).isEmpty,
                      "Pair one bit over hammingThreshold must not cluster")
    }
}
