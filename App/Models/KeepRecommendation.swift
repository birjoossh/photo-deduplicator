import Foundation
import DedupEngine

/// The engine's keep recommendation for one duplicate group (TDS-040–TDS-044).
///
/// This is a value type; it is immutable once produced by the ranking stage.
/// Ranking is independent of group membership (TDS-009, TDS-081).
///
/// When `keepAssetID` is nil the recommendation is neutral and the UI must
/// convey uncertainty — never show "safe to delete" language (REQ-086).
struct KeepRecommendation: Sendable, Equatable {
    /// Stable ID of the `ReviewGroup` this recommendation applies to (TDS-040).
    let groupID: String

    /// The asset the engine recommends keeping. `nil` means neutral — no clear
    /// winner (TDS-041). The ranking stage emits neutral when the quality margin
    /// between the top two candidates is below `Thresholds.neutralIfMarginBelow`.
    let keepAssetID: String?

    /// Per-signal scores that contributed to this recommendation, keyed by
    /// signal name. Retained for debugging and future tuning (TDS-042, TDS-072).
    /// Keys follow the `ranking.weights` keys in `thresholds-v1.json`.
    let rankingScores: [String: Double]

    /// How confident the engine is in this recommendation (TDS-043).
    /// Maps to `ui_confidence_buckets` in `thresholds-v1.json` via
    /// `ConfidenceBucket.from(margin:)`.
    let confidenceBucket: ConfidenceBucket

    /// Primary explanation tags for the recommended keep asset (TDS-044).
    /// Empty for neutral recommendations. Never contains "safe to delete" copy.
    let explanationTags: [ExplanationTag]

    // MARK: - Convenience

    /// `true` when this recommendation is neutral (no clear winner found).
    var isNeutral: Bool { keepAssetID == nil }
}

// MARK: - ConfidenceBucket

/// Discrete confidence levels that map to the `ui_confidence_buckets` labels in
/// `thresholds-v1.json` (TDS-043, TDS-104).
///
/// UI copy must use the `label` property — no ad-hoc strings in views.
enum ConfidenceBucket: String, Sendable, Equatable, CaseIterable {
    /// Quality margin ≥ `Thresholds.confidentWinnerMargin` (≥ 0.12).
    /// Label: "High confidence" from `thresholds-v1.json`.
    case high

    /// Quality margin between medium threshold and `confidentWinnerMargin`.
    /// Label: "Likely".
    case medium

    /// Quality margin between low threshold and medium threshold.
    /// Label: "Possible".
    case low

    /// Quality margin < `Thresholds.neutralIfMarginBelow` (< 0.05).
    /// Label: "Review manually".
    case neutral

    /// Human-readable label from `thresholds-v1.json` → `ui_confidence_buckets`.
    var label: String {
        switch self {
        case .high:    return "High confidence"
        case .medium:  return "Likely"
        case .low:     return "Possible"
        case .neutral: return "Review manually"
        }
    }

    /// Derive the confidence bucket from the quality score margin between the
    /// top and second candidates.
    ///
    /// Thresholds from `config/thresholds-v1.json`:
    /// - neutral:  margin < 0.05  (`Thresholds.neutralIfMarginBelow`)
    /// - high:     margin ≥ 0.12  (`Thresholds.confidentWinnerMargin`)
    /// - medium:   0.05 … < 0.12
    /// - low:      ≥ 0.05 and < medium boundary (same range as medium for now)
    ///
    /// The mapping uses only `neutralIfMarginBelow` and `confidentWinnerMargin`
    /// from `Thresholds` — no magic numbers here.
    ///
    /// This method governs **ranking explanation copy and labeling only** (TDS-083,
    /// TDS-104). It must NOT gate preselection or the default kept copy — use
    /// `from(closeness:)` for that (TDS-215, TDS-216).
    static func from(margin: Double) -> ConfidenceBucket {
        if margin < Thresholds.neutralIfMarginBelow {
            return .neutral
        } else if margin >= Thresholds.confidentWinnerMargin {
            return .high
        } else {
            // Between neutral and confident — use medium/low split at midpoint.
            let midpoint = (Thresholds.neutralIfMarginBelow + Thresholds.confidentWinnerMargin) / 2
            return margin >= midpoint ? .medium : .low
        }
    }

    /// Derive the confidence bucket from a similarity closeness value [0, 1].
    ///
    /// Used to gate preselection and the default kept copy on the group's
    /// duplicate-similarity confidence, NOT on the ranking-margin confidence
    /// (TDS-215, TDS-216, REQ-128, REQ-050, REQ-086).
    ///
    /// Thresholds from `config/thresholds-v1.json` → `ui_confidence_buckets`:
    /// - high:    closeness ≥ 0.92  (`Thresholds.confidenceBucketHighMin`)
    /// - medium:  closeness ≥ 0.82  (`Thresholds.confidenceBucketMediumMin`)
    /// - low:     closeness ≥ 0.70  (`Thresholds.confidenceBucketLowMin`)
    /// - neutral: closeness < 0.70  (REQ-086 guard: suppress preselection)
    static func from(closeness: Double) -> ConfidenceBucket {
        if closeness >= Thresholds.confidenceBucketHighMin {
            return .high
        } else if closeness >= Thresholds.confidenceBucketMediumMin {
            return .medium
        } else if closeness >= Thresholds.confidenceBucketLowMin {
            return .low
        } else {
            return .neutral
        }
    }
}
