import Foundation

/// Single source of truth for all tunable detection constants.
///
/// Every stage of the pipeline (perceptual clustering, the app's Vision-based
/// stage-2 verification, and junk detection) reads its limits from here so the
/// behavior can be tuned in exactly one place. Do not hard-code these values
/// elsewhere (TDS-103).
///
/// These values mirror `config/thresholds-v1.json` (version: "thresholds-v1").
/// Any change to values here is a behavior change and requires TASK-X-002 review.
public enum Thresholds {

    // MARK: - Candidate Generation (mirrors thresholds-v1.json → candidate_generation)

    /// Maximum time, in seconds, between two photos' creation dates for them to
    /// be eligible to cluster together (bursts excepted). Keeps near-duplicate
    /// detection scoped to photos taken around the same moment.
    /// Source: `thresholds-v1.json` → `candidate_generation.time_window_seconds`
    public static let timeWindow: TimeInterval = 120

    /// Maximum Hamming distance for burst-neighbor candidates.
    /// Source: `thresholds-v1.json` → `candidate_generation.burst_neighbor_distance`
    public static let burstNeighborDistance: Int = 8

    /// Minimum similarity score for a pair to pass the lightweight prefilter
    /// before being forwarded to the full similarity scoring stage.
    /// Source: `thresholds-v1.json` → `candidate_generation.prefilter_similarity_min`
    public static let prefilterSimilarityMin: Double = 0.72

    /// Maximum candidate pairs emitted per asset. Bounds fanout on dense
    /// sections of the library (TDS-065).
    /// Source: `thresholds-v1.json` → `candidate_generation.max_candidate_pairs_per_asset`
    public static let maxCandidatePairsPerAsset: Int = 40

    /// Maximum Hamming distance (in bits, out of 64) between two dHashes for the
    /// images to be considered perceptually similar. Lower = stricter matching.
    /// Derived from `burstNeighborDistance` — the burst window is the tight
    /// clustering threshold used to identify likely duplicates.
    public static let hammingThreshold: Int = burstNeighborDistance

    // MARK: - Similarity Scoring (mirrors thresholds-v1.json → similarity)

    /// Feature-print distance below which two assets are classified as
    /// `exactDuplicate`. Expressed as a normalized closeness fraction [0,1].
    /// A pair must score at or above this to be exact.
    /// Source: `thresholds-v1.json` → `similarity.exact_duplicate_min`
    public static let exactDuplicateMin: Double = 0.985

    /// Feature-print closeness minimum for `nearDuplicate` classification.
    /// Pairs at or above this (but below `exactDuplicateMin`) are near-duplicates.
    /// Source: `thresholds-v1.json` → `similarity.near_duplicate_min`
    public static let nearDuplicateMin: Double = 0.91

    /// Pairs with closeness below this value are dropped before group formation.
    /// Source: `thresholds-v1.json` → `similarity.weak_pair_reject_below`
    public static let weakPairRejectBelow: Double = 0.78

    /// Minimum closeness required for two assets to be linked as cluster members.
    /// Source: `thresholds-v1.json` → `similarity.cluster_link_min`
    public static let clusterLinkMin: Double = 0.88

    /// Maximum normalized distance between two Vision `VNFeaturePrint`s for the
    /// app's stage-2 verification to confirm a duplicate. Smaller = stricter.
    /// Consumed by the iOS layer, not by this pure package.
    /// Derived from `nearDuplicateMin`: distance = 1.0 - closeness.
    public static let featurePrintDistance: Float = Float(1.0 - nearDuplicateMin)

    // MARK: - Ranking (mirrors thresholds-v1.json → ranking)

    /// Margin above which the best-shot winner is considered a confident recommendation.
    /// Source: `thresholds-v1.json` → `ranking.confident_winner_margin`
    public static let confidentWinnerMargin: Double = 0.12

    /// Margin below which the ranking result is neutral — no confident recommendation.
    /// Source: `thresholds-v1.json` → `ranking.neutral_if_margin_below`
    public static let neutralIfMarginBelow: Double = 0.05

    // MARK: - Junk Detection (mirrors thresholds-v1.json → junk)

    /// Size threshold, in bytes, above which a video is flagged as a "large
    /// video" candidate by junk detection (100 MB / 104_857_600 bytes).
    /// Source: `thresholds-v1.json` → `junk.large_video_bytes_min`
    public static let largeVideoBytes: Int64 = 104_857_600

    /// Minimum confidence score for screenshot detection.
    /// Source: `thresholds-v1.json` → `junk.screenshot_confidence_min`
    public static let screenshotConfidenceMin: Double = 0.95

    // MARK: - UI Confidence Buckets (mirrors thresholds-v1.json → ui_confidence_buckets)

    /// Minimum closeness for the "High confidence" label.
    /// Source: `thresholds-v1.json` → `ui_confidence_buckets.high.min`
    public static let confidenceBucketHighMin: Double = 0.92

    /// Minimum closeness for the "Likely" label.
    /// Source: `thresholds-v1.json` → `ui_confidence_buckets.medium.min`
    public static let confidenceBucketMediumMin: Double = 0.82

    /// Minimum closeness for the "Possible" label.
    /// Source: `thresholds-v1.json` → `ui_confidence_buckets.low.min`
    public static let confidenceBucketLowMin: Double = 0.70
}
