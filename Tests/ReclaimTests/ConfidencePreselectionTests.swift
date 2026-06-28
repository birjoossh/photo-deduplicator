import XCTest
@testable import Reclaim
import DedupEngine

/// Tests for confidence-aware preselection (TASK-M4-004).
/// Verifies TDS-206 / REQ-050 / REQ-086: neutral/low groups never pre-check any member.
final class ConfidencePreselectionTests: XCTestCase {

    // MARK: - Helpers

    /// Makes a burst cluster of `count` assets, all with the same burst ID.
    /// When `sharpIndex` is set, that asset gets a sharp image (high quality);
    /// all others get a flat (low quality) image.
    private func makeBurstCluster(
        count: Int,
        sharpIndex: Int? = nil,
        burst: String = "B1"
    ) -> ([AssetSummary], [String: GrayscaleImage]) {
        let assets = (0..<count).map { i in
            Fixtures.asset("\(i)", secondsAfterEpoch: TimeInterval(i), burst: burst)
        }
        var images: [String: GrayscaleImage] = [:]
        for (i, asset) in assets.enumerated() {
            if i == sharpIndex {
                images[asset.id] = Fixtures.sharp()
            } else {
                images[asset.id] = Fixtures.flat()
            }
        }
        return (assets, images)
    }

    // MARK: - High confidence: non-keep members pre-checked

    func testHighConfidenceGroupPreChecksNonKeepMembers() async {
        // sharp() vs flat() gives a large quality margin → .high confidence.
        let (assets, images) = makeBurstCluster(count: 3, sharpIndex: 0)
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
        let result = await engine.scan(assets: assets)

        let dups = result.groups(in: .duplicates)
        XCTAssertEqual(dups.count, 1, "Should form one duplicate group")

        guard let group = dups.first else { return }
        let keepID = group.suggestedKeepID
        XCTAssertNotNil(keepID, "High confidence group must have a keep")
        // The keep asset must NOT be pre-checked.
        if let keepID {
            XCTAssertFalse(group.preCheckedIDs.contains(keepID),
                           "Keep asset must not be pre-checked (TDS-206)")
        }
        // All non-keep members must be pre-checked.
        let nonKeep = group.members.filter { $0.id != keepID }
        for member in nonKeep {
            XCTAssertTrue(group.preCheckedIDs.contains(member.id),
                          "Non-keep member \(member.id) must be pre-checked for high confidence (TDS-206)")
        }
    }

    // MARK: - Confidently-duplicate group with equal-quality copies (TASK-M6-001)

    func testNeutralGroupHasNoPreCheckedIDs() async {
        // TASK-M6-001 / TDS-216: renamed scenario — burst cluster with equal-quality copies.
        // Quality margin ≈ 0 → confidenceBucket = .neutral (ranking label only).
        // But groupSimilarityConfidence = .medium (dHash similarity floor 0.875 ≥ 0.82).
        // The group IS confidently duplicate, so a keep must be selected and non-keep
        // members must be pre-checked — regardless of how similar the quality scores are
        // (REQ-128, TDS-215, TDS-216).
        let (assets, images) = makeBurstCluster(count: 2, sharpIndex: nil)
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
        let result = await engine.scan(assets: assets)

        let dups = result.groups(in: .duplicates)
        guard let group = dups.first else {
            XCTFail("Burst cluster must form a duplicate group")
            return
        }
        // A keep must be chosen (REQ-128) even though the ranking is neutral.
        XCTAssertNotNil(group.suggestedKeepID,
                        "Confidently-duplicate burst group must have a suggestedKeepID (REQ-128, TDS-216)")
        // Non-keep members must be pre-checked.
        if let keepID = group.suggestedKeepID {
            XCTAssertFalse(group.preCheckedIDs.contains(keepID),
                           "Keep asset must not be pre-checked")
            let nonKeep = group.members.filter { $0.id != keepID }
            for member in nonKeep {
                XCTAssertTrue(group.preCheckedIDs.contains(member.id),
                              "Non-keep member \(member.id) must be pre-checked (TDS-216)")
            }
        }
    }

    func testNeutralGroupWithNilKeepNeverPreChecksAll() async {
        // TASK-M6-001 / TDS-216: renamed scenario — 3-member burst, all equal quality.
        // Old test asserted nil keepID + empty preCheckedIDs (that was encoding the bug).
        // New correct behavior: dHash similarity floor → .medium groupSimilarityConfidence
        // → deterministic keep chosen + N-1 members pre-checked (REQ-128, TDS-216).
        let (assets, images) = makeBurstCluster(count: 3, sharpIndex: nil)
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
        let result = await engine.scan(assets: assets)

        let dups = result.groups(in: .duplicates)
        guard let group = dups.first else {
            XCTFail("3-member burst cluster must form a duplicate group")
            return
        }
        // After fix: a keep IS chosen for confidently-duplicate groups (REQ-128).
        XCTAssertNotNil(group.suggestedKeepID,
                        "Confidently-duplicate group must have a suggestedKeepID even with equal quality (REQ-128)")
        // Exactly N-1 members must be pre-checked (the keep is excluded).
        let expectedPreChecked = group.members.count - 1
        XCTAssertEqual(group.preCheckedIDs.count, expectedPreChecked,
                       "N-1 non-keep members must be pre-checked (TDS-216)")
    }

    // MARK: - REQ-086 guard: ConfidenceBucket.from(closeness:) invariant (TASK-M6-001)

    func testLowSimilarityConfidenceGroupIsNeutral() {
        // Unit test of ConfidenceBucket.from(closeness:) (TDS-215, REQ-086, TASK-M6-001).
        // Values below confidenceBucketLowMin (0.70) must map to .neutral — the REQ-086 guard.
        XCTAssertEqual(ConfidenceBucket.from(closeness: 0.0), .neutral,
                       "Closeness 0.0 must be .neutral (REQ-086)")
        XCTAssertEqual(ConfidenceBucket.from(closeness: 0.69), .neutral,
                       "Closeness 0.69 is below confidenceBucketLowMin — must be .neutral")

        // Boundary: at or above confidenceBucketLowMin → not neutral.
        XCTAssertEqual(ConfidenceBucket.from(closeness: 0.70), .low,
                       "Closeness at confidenceBucketLowMin (0.70) must be .low")
        XCTAssertEqual(ConfidenceBucket.from(closeness: 0.82), .medium,
                       "Closeness at confidenceBucketMediumMin (0.82) must be .medium")
        XCTAssertEqual(ConfidenceBucket.from(closeness: 0.92), .high,
                       "Closeness at confidenceBucketHighMin (0.92) must be .high")

        // Invariant: dHash-formed clusters must always map to at least .medium.
        // dHashClusterCloseness = 1 - hammingThreshold/64 = 1 - 8/64 = 0.875 (TDS-215).
        let dHashCloseness = 1.0 - Double(Thresholds.hammingThreshold) / 64.0
        let bucket = ConfidenceBucket.from(closeness: dHashCloseness)
        XCTAssertNotEqual(bucket, .neutral,
                          "dHash-formed clusters must never be neutral — REQ-086 guard is not triggered for them")
        XCTAssertNotEqual(bucket, .low,
                          "dHash floor 0.875 is above confidenceBucketMediumMin (0.82) — must reach at least .medium")
    }

    // MARK: - Ranking confidence is independent of preselection (TASK-M6-001)

    func testLowConfidenceGroupHasNoPreCheckedIDs() async {
        // TASK-M6-001: After the fix, preselection is gated on groupSimilarityConfidence
        // (similarity closeness), NOT on confidenceBucket (ranking margin).
        // A dHash-formed group always has groupSimilarityConfidence >= .medium (floor 0.875).
        // So a group with a low/neutral RANKING confidence still gets preselection.
        //
        // This test now verifies the interface contract:
        //   - A keep IS chosen (dHash similarity confidence enables it)
        //   - The keep is NOT pre-checked
        //   - Non-keep members ARE pre-checked
        // The ranking confidenceBucket (low/neutral for near-equal scores) still governs
        // explanation tags only — not preselection.
        let assets = [
            Fixtures.asset("a", secondsAfterEpoch: 0, burst: "B"),
            Fixtures.asset("b", secondsAfterEpoch: 1, burst: "B"),
        ]
        let images: [String: GrayscaleImage] = [
            "a": Fixtures.gradient(),
            "b": Fixtures.flat(64)   // close but not identical
        ]
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
        let result = await engine.scan(assets: assets)

        let dups = result.groups(in: .duplicates)
        guard let group = dups.first else { return }

        // After TASK-M6-001: dHash-formed group has similarity confidence >= .medium.
        // A keep must be chosen and non-keeps pre-checked (REQ-128, TDS-216).
        XCTAssertNotNil(group.suggestedKeepID,
                        "dHash-formed group must have a suggestedKeepID (REQ-128, TASK-M6-001)")
        if let keepID = group.suggestedKeepID {
            XCTAssertFalse(group.preCheckedIDs.contains(keepID),
                           "Keep asset must not be pre-checked (TDS-206)")
            let nonKeep = group.members.filter { $0.id != keepID }
            for member in nonKeep {
                XCTAssertTrue(group.preCheckedIDs.contains(member.id),
                              "Non-keep member must be pre-checked for confidently-duplicate group (TDS-216)")
            }
        }
    }

    // MARK: - Junk groups: always pre-checked (unchanged by TASK-M4-004)

    func testJunkGroupPreCheckedIDsUnaffected() async {
        let screenshotAsset = Fixtures.asset("ss", screenshot: true)
        let engine = AnalysisEngine(
            thumbnailLoader: StubThumbnailLoader(["ss": Fixtures.gradient()])
        )
        let result = await engine.scan(assets: [screenshotAsset])

        let screenshots = result.groups(in: .screenshots)
        XCTAssertFalse(screenshots.isEmpty, "Screenshot group should be present")
        if let group = screenshots.first {
            XCTAssertEqual(group.preCheckedIDs, Set(group.members.map(\.id)),
                           "Junk group must pre-check ALL members — TASK-M4-004 must not change this (TDS-206)")
        }
    }
}
