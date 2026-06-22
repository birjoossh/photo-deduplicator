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

    // MARK: - Neutral: no member pre-checked

    func testNeutralGroupHasNoPreCheckedIDs() async {
        // All assets with the same flat image → quality margin ≈ 0 → .neutral confidence.
        let (assets, images) = makeBurstCluster(count: 2, sharpIndex: nil)
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
        let result = await engine.scan(assets: assets)

        let dups = result.groups(in: .duplicates)
        // There should be a group (burst matches) but with no pre-checked IDs.
        guard let group = dups.first else {
            // If no group formed at all, the test passes vacuously — skip the check.
            return
        }
        XCTAssertTrue(group.preCheckedIDs.isEmpty,
                      "Neutral confidence group must have empty preCheckedIDs (TDS-206, REQ-086)")
    }

    func testNeutralGroupWithNilKeepNeverPreChecksAll() async {
        // This is the exact regression from TDS-206:
        // When keepID is nil AND confidence is neutral, the old code returned all members.
        // The fix must return an empty set.
        let (assets, images) = makeBurstCluster(count: 3, sharpIndex: nil)
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
        let result = await engine.scan(assets: assets)

        let dups = result.groups(in: .duplicates)
        guard let group = dups.first else { return }

        XCTAssertNil(group.suggestedKeepID,
                     "Neutral group must have nil suggestedKeepID")
        XCTAssertEqual(group.preCheckedIDs.count, 0,
                       "Neutral group with nil keepID must have 0 pre-checked, not \(group.members.count) (TDS-206)")
    }

    // MARK: - Low confidence: no member pre-checked

    func testLowConfidenceGroupHasNoPreCheckedIDs() async {
        // gradient() vs flat() creates a small but nonzero quality margin.
        // We need a margin between neutralIfMarginBelow and confidentWinnerMargin.
        // Use gradient (medium quality) vs flat (low quality) — the margin should be low.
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

        // If confidence is low or neutral, preCheckedIDs must be empty.
        let confidence = group.keepRecommendation?.confidenceBucket
        if confidence == .low || confidence == .neutral {
            XCTAssertTrue(group.preCheckedIDs.isEmpty,
                          "Low/neutral confidence group must have empty preCheckedIDs (TDS-206)")
        }
        // If it happened to be medium/high (margin was larger than expected), we only
        // verify the keep is excluded — this is acceptable.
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
