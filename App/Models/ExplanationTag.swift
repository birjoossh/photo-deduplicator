import Foundation

/// Human-readable rationale attached to a `KeepRecommendation` or `ReviewGroup`.
///
/// Cases align with the signals available in `QualityScore` — only signals
/// that the engine actually computes are represented here (TDS-044).
///
/// Trust copy stays within the vocabulary of `ui_confidence_buckets` labels
/// in `thresholds-v1.json`. No "safe to delete" language (REQ-086).
enum ExplanationTag: String, Sendable, Equatable, CaseIterable {

    // MARK: Keep reasons (why this asset is suggested to keep)

    /// The engine found this asset sharper (higher Laplacian variance) than its
    /// group peers. Signal: `QualityScore.laplacianVariance`.
    case sharper

    /// This asset has a higher pixel count than its group peers.
    /// Signal: `AssetSummary.pixelWidth × pixelHeight`.
    case higherResolution

    /// The two signals (sharpness + resolution) point to this asset without
    /// a single dominant reason.
    case betterOverall

    // MARK: Removal reasons (why this asset is suggested for removal)

    /// This asset is less sharp than the kept asset.
    case lessSharp

    /// This asset has fewer pixels than the kept asset.
    case lowerResolution

    /// The assets score so similarly that no automated reason is reliable.
    /// Used alongside `.neutral` confidence bucket.
    case similarQuality

    // MARK: Group-level tags

    /// Members are from the same burst sequence.
    case burstShots

    /// Members are near-duplicates (similar but not identical).
    case nearDuplicate

    // MARK: - Display helpers

    /// Short label shown under a photo cell badge. No "safe to delete" language.
    var keepLabel: String {
        switch self {
        case .sharper:          return "Sharper"
        case .higherResolution: return "Higher res"
        case .betterOverall:    return "Better quality"
        case .lessSharp:        return "Less sharp"
        case .lowerResolution:  return "Lower res"
        case .similarQuality:   return "Similar quality"
        case .burstShots:       return "Burst shots"
        case .nearDuplicate:    return "Near-duplicate"
        }
    }
}
