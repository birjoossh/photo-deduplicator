import XCTest
@testable import Reclaim
import DedupEngine

/// Tests for ExplanationTag model and trust-copy constraints.
/// Satisfies TASK-M2-005, REQ-089, REQ-107, REQ-119, TDS-039, TDS-044, TDS-124.
@MainActor
final class ExplanationTagTests: XCTestCase {

    // MARK: - ConfidenceBucket label vocabulary

    /// All UI copy must come from the `ui_confidence_buckets` labels in thresholds-v1.json.
    /// No "safe to delete" language (REQ-086).
    func testConfidenceBucketLabelsMatchAllowedVocabulary() {
        let allowedLabels: Set<String> = [
            "High confidence", "Likely", "Possible", "Review manually"
        ]
        for bucket in ConfidenceBucket.allCases {
            XCTAssertTrue(allowedLabels.contains(bucket.label),
                          "ConfidenceBucket.\(bucket).label '\(bucket.label)' is not in allowed vocabulary")
        }
    }

    func testNeutralLabelIsReviewManually() {
        XCTAssertEqual(ConfidenceBucket.neutral.label, "Review manually")
    }

    func testHighLabelIsHighConfidence() {
        XCTAssertEqual(ConfidenceBucket.high.label, "High confidence")
    }

    /// Verify that no label contains "safe to delete" language (REQ-086).
    func testNoSafeToDeleteLanguageInBucketLabels() {
        for bucket in ConfidenceBucket.allCases {
            XCTAssertFalse(bucket.label.lowercased().contains("safe"),
                           "Label must not contain 'safe': '\(bucket.label)'")
            XCTAssertFalse(bucket.label.lowercased().contains("delete"),
                           "Label must not contain 'delete': '\(bucket.label)'")
        }
    }

    // MARK: - ExplanationTag keep labels

    func testExplanationTagKeepLabelsAreHumanReadable() {
        for tag in ExplanationTag.allCases {
            XCTAssertFalse(tag.keepLabel.isEmpty, "ExplanationTag.\(tag).keepLabel must not be empty")
        }
    }

    func testSharperTagLabel() {
        XCTAssertEqual(ExplanationTag.sharper.keepLabel, "Sharper")
    }

    func testHigherResolutionTagLabel() {
        XCTAssertEqual(ExplanationTag.higherResolution.keepLabel, "Higher res")
    }

    func testNoSafeToDeleteLanguageInExplanationTags() {
        for tag in ExplanationTag.allCases {
            XCTAssertFalse(tag.keepLabel.lowercased().contains("safe"),
                           "ExplanationTag.\(tag).keepLabel must not contain 'safe'")
            XCTAssertFalse(tag.keepLabel.lowercased().contains("delete"),
                           "ExplanationTag.\(tag).keepLabel must not contain 'delete'")
        }
    }

    // MARK: - ConfidenceBucket.from(margin:) mapping

    func testNeutralBucketBelowNeutralThreshold() {
        let margin = Thresholds.neutralIfMarginBelow - 0.001
        XCTAssertEqual(ConfidenceBucket.from(margin: margin), .neutral)
    }

    func testNeutralBucketAtExactlyZeroMargin() {
        XCTAssertEqual(ConfidenceBucket.from(margin: 0), .neutral)
    }

    func testHighBucketAtOrAboveConfidentWinnerMargin() {
        let margin = Thresholds.confidentWinnerMargin
        XCTAssertEqual(ConfidenceBucket.from(margin: margin), .high)

        let large = Thresholds.confidentWinnerMargin + 0.1
        XCTAssertEqual(ConfidenceBucket.from(margin: large), .high)
    }

    func testMediumOrLowBucketBetweenNeutralAndConfident() {
        let midMargin = (Thresholds.neutralIfMarginBelow + Thresholds.confidentWinnerMargin) / 2
        let bucket = ConfidenceBucket.from(margin: midMargin)
        // The exact bucket depends on implementation, but it must not be neutral or high.
        XCTAssertNotEqual(bucket, .neutral, "Mid-range margin must not be neutral")
        XCTAssertNotEqual(bucket, .high, "Mid-range margin must not be high confidence")
    }

    func testBucketFromMarginIsConfigBacked() {
        // Validate that the mapping uses Thresholds values, not magic numbers.
        // If neutral threshold changes, the classification boundary should shift.
        let justAboveNeutral = Thresholds.neutralIfMarginBelow + 0.001
        XCTAssertNotEqual(ConfidenceBucket.from(margin: justAboveNeutral), .neutral,
                          "Margin just above neutral threshold must not be neutral")
    }

    // MARK: - KeepRecommendation model

    func testKeepRecommendationNeutralWhenKeepIDIsNil() {
        let rec = KeepRecommendation(
            groupID: "g1",
            keepAssetID: nil,
            rankingScores: [:],
            confidenceBucket: .neutral,
            explanationTags: []
        )
        XCTAssertTrue(rec.isNeutral)
    }

    func testKeepRecommendationNotNeutralWhenKeepIDPresent() {
        let rec = KeepRecommendation(
            groupID: "g1",
            keepAssetID: "a",
            rankingScores: ["a": 0.9, "b": 0.7],
            confidenceBucket: .high,
            explanationTags: [.sharper]
        )
        XCTAssertFalse(rec.isNeutral)
        XCTAssertEqual(rec.explanationTags, [.sharper])
    }

    // MARK: - Engine produces explanation tags for high-sharpness winner

    func testEngineProducesExplanationTagsForSharpWinner() async {
        let images = [
            "sharp": Fixtures.sharp(),
            "flat": Fixtures.flat()
        ]
        let assets = [
            Fixtures.asset("sharp", width: 4000, height: 3000, burst: "B"),
            Fixtures.asset("flat", width: 4000, height: 3000, burst: "B")
        ]
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
        let result = await engine.scan(assets: assets)

        let group = result.groups(in: .duplicates).first
        XCTAssertNotNil(group, "Should produce a duplicate group")
        XCTAssertEqual(group?.suggestedKeepID, "sharp", "Sharp image should be recommended keep")

        let rec = group?.keepRecommendation
        XCTAssertNotNil(rec, "Keep recommendation must be set")
        XCTAssertFalse(rec?.explanationTags.isEmpty ?? true,
                       "Explanation tags must be non-empty when there is a clear winner")
    }

    func testEngineEmitsNeutralRecommendationWhenScoresAreClose() async {
        // Two assets with nearly identical quality scores (same image, same dimensions).
        // TASK-M6-001: After the fix, the RANKING confidenceBucket is still .neutral (margin = 0),
        // because confidenceBucket governs explanation/labeling only (TDS-009, TDS-083).
        // However, the group's SIMILARITY confidence is .medium (dHash floor 0.875 ≥ 0.82),
        // so a deterministic keep IS chosen and keepAssetID is NOT nil (REQ-128, TDS-216).
        let images = [
            "a": Fixtures.gradient(),
            "b": Fixtures.gradient()
        ]
        let assets = [
            Fixtures.asset("a", width: 4000, height: 3000, burst: "B"),
            Fixtures.asset("b", width: 4000, height: 3000, burst: "B")
        ]
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
        let result = await engine.scan(assets: assets)

        let group = result.groups(in: .duplicates).first
        let rec = group?.keepRecommendation
        XCTAssertNotNil(rec)

        // The ranking confidenceBucket is still .neutral (margin = 0), governing labels only.
        if let rec {
            XCTAssertEqual(rec.confidenceBucket, .neutral,
                           "Identical-quality assets must still produce a neutral RANKING confidence bucket (TDS-083)")
            // TASK-M6-001: keepAssetID is now non-nil for dHash-formed groups.
            // A deterministic tiebreak (byteSize → creationDate → id) picks a keep even when
            // ranking is neutral. This is the correct REQ-128 behavior.
            XCTAssertNotNil(rec.keepAssetID,
                            "Confidently-duplicate group must have a keepAssetID even with equal quality (REQ-128, TASK-M6-001)")
        }
    }

    func testGroupTypeIsSetForDuplicateGroups() async {
        let images = ["a": Fixtures.gradient(), "b": Fixtures.gradient()]
        let assets = [
            Fixtures.asset("a", burst: "B"),
            Fixtures.asset("b", burst: "B")
        ]
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
        let result = await engine.scan(assets: assets)

        let group = result.groups(in: .duplicates).first
        XCTAssertNotNil(group?.groupType, "Duplicate groups must have a groupType")
        XCTAssertNotNil(group?.groupConfidence, "Duplicate groups must have a groupConfidence")
    }
}
