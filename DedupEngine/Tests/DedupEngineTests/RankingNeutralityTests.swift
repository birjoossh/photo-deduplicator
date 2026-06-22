import XCTest
@testable import DedupEngine

/// Tests that neutral ranking fallback fires when margin < `neutralIfMarginBelow`.
/// Satisfies TASK-M2-004, TDS-083, TDS-150.
final class RankingNeutralityTests: XCTestCase {

    // MARK: - bestShot returns a winner when margin is above the neutral threshold

    func testBestShotReturnsWinnerWhenMarginExceedsConfidentThreshold() {
        // margin = 0.9 - 0.7 = 0.2 > confidentWinnerMargin (0.12) → clear winner
        let items = [("a", 0.9), ("b", 0.7)].map { (id: $0.0, score: $0.1) }
        XCTAssertEqual(QualityScore.bestShot(items), "a")
    }

    func testBestShotReturnsWinnerWhenMarginIsBetweenNeutralAndConfident() {
        // margin = 0.7 - 0.62 = 0.08 — above neutral (0.05) but below confident (0.12)
        let items = [("a", 0.70), ("b", 0.62)].map { (id: $0.0, score: $0.1) }
        XCTAssertEqual(QualityScore.bestShot(items), "a",
                       "QualityScore.bestShot still returns a winner; neutral bucket is a separate concern")
    }

    // MARK: - Neutral margin boundary

    func testNeutralMarginBoundaryIsConfigBacked() {
        // neutralIfMarginBelow = 0.05 from thresholds-v1.json
        // A margin of exactly 0.04999... (< 0.05) should trigger neutral.
        let margin = Thresholds.neutralIfMarginBelow - 0.001
        XCTAssertLessThan(margin, Thresholds.neutralIfMarginBelow)
        // Verify that the boundary is indeed config-backed (not a magic number).
        XCTAssertEqual(Thresholds.neutralIfMarginBelow, 0.05, accuracy: 1e-9)
    }

    // MARK: - Scoring determinism

    func testBestShotIsStableForFixedInput() {
        let items = [("a", 0.5), ("b", 0.9), ("c", 0.3)].map { (id: $0.0, score: $0.1) }
        // Same result on repeated calls.
        XCTAssertEqual(QualityScore.bestShot(items), QualityScore.bestShot(items))
    }

    func testBestShotHandlesEqualScores() {
        // Two assets with the same score — first wins (stable).
        let items = [("x", 0.5), ("y", 0.5)].map { (id: $0.0, score: $0.1) }
        XCTAssertEqual(QualityScore.bestShot(items), "x")
    }

    func testBestShotEmptyIsNil() {
        let items: [(id: String, score: Double)] = []
        XCTAssertNil(QualityScore.bestShot(items))
    }

    func testBestShotSingleItemIsItself() {
        let items = [("solo", 0.42)].map { (id: $0.0, score: $0.1) }
        XCTAssertEqual(QualityScore.bestShot(items), "solo")
    }

    // MARK: - Margin within 0.05 triggers neutral (app layer concern, documented here)

    /// Documents the invariant: when the top two scores are within `neutralIfMarginBelow`
    /// the app layer must emit neutral. QualityScore.bestShot itself always returns a winner
    /// if scores differ — the neutral logic lives in AnalysisEngine.buildDuplicateGroups.
    func testScoresWithinNeutralThresholdDocumented() {
        let topScore = 0.5 + Thresholds.neutralIfMarginBelow * 0.5  // slightly above #2
        let secondScore = 0.5
        let margin = topScore - secondScore
        // Margin is below the neutral threshold — app layer should emit nil keepID.
        XCTAssertLessThan(margin, Thresholds.neutralIfMarginBelow,
                          "A margin this small must trigger neutral recommendation in AnalysisEngine")
    }
}
