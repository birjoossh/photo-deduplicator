import Foundation

/// Centralized identity, container, and tuning constants. Single source of truth
/// for values that were placeholder `com.example.*` in early drafts (see
/// `DECISIONS.md`).
enum AppConfig {
    static let appGroupID = "group.com.brijgupta.reclaim"
    static let urlScheme = "reclaim"
    /// Host used in the extension → app deep link, e.g. `reclaim://share`.
    static let shareHandoffHost = "share"
}

/// Tunable analysis parameters owned by the app layer. Detection thresholds that
/// belong to the pure engine live in `DedupEngine.Thresholds`.
///
/// Performance targets documented here (TASK-M2-008, TDS-105–TDS-112):
/// - Scan time ≤ 5 seconds per 1,000 image assets on iPhone 12 or newer.
/// - Memory headroom ≥ 50 MB free during a 1,000-asset scan in the main app.
/// - Main thread never blocked for more than 16 ms (one frame) by analysis work.
///
/// `analysisBatchSize` and `thumbnailMaxDimension` are the primary performance
/// tuning levers. Changes to these values require performance regression review
/// (TASK-X-002, TDS-112). See `DECISIONS.md` for rationale.
enum AnalysisConfig {
    /// Max dimension (px) of the rendition loaded for on-device analysis. Big
    /// enough for dHash + Vision feature prints, small enough to stay fast and
    /// memory-light (TDS §13). 256 px confirmed adequate for perceptual hashing.
    /// Tuned value — do not raise without performance regression review (TDS-109).
    static let thumbnailMaxDimension: CGFloat = 256

    /// Assets are processed in batches wrapped in autoreleasepool to bound peak
    /// memory on large libraries (TDS §4).
    /// Matches `thresholds-v1.json` → `streaming.ingest_sub_batch_size` (200).
    /// Tuned value — do not raise without performance regression review (TDS-111).
    static let analysisBatchSize = 200
}

/// Presentation constants derived from `config/thresholds-v1.json` → `presentation` section.
/// These values are intentionally inlined (the JSON is static build-time config) so they
/// can be used from SwiftUI views without a bundle-read. If the JSON values change, update
/// these constants in sync (TASK-X-002 covers threshold-change reviews).
///
/// TDS-196: Zoom is purely presentational — it must never affect selection or analysis output.
enum PresentationConfig {
    /// Ordered column counts for grid zoom levels, from fewest (largest cells) to most (smallest).
    /// Source: `thresholds-v1.json` → `presentation.grid_zoom_columns`.
    static let gridZoomColumns: [Int] = [2, 3, 4, 5, 7]

    /// Index into `gridZoomColumns` for the default zoom level.
    /// Source: `thresholds-v1.json` → `presentation.default_zoom_columns` (4 columns = index 2).
    static let defaultZoomIndex: Int = 2   // gridZoomColumns[2] == 4

    /// Target thumbnail pixel dimension for grid cells (matches engine thumbnail size).
    /// Source: `thresholds-v1.json` → `presentation.thumbnail_target_px`.
    static let thumbnailTargetPx: Int = 256

    /// Groups with more than this many members default to collapsed in the review grid.
    /// The collapsed-by-default decision is recorded in `DECISIONS.md` (TASK-X-004).
    /// This is a named constant — not a magic number (TDS-103).
    /// Source: DECISIONS.md ADR; corresponds to `large_group_collapse_threshold`.
    static let largeGroupCollapseThreshold: Int = 5
}

/// Constants derived from `config/thresholds-v1.json` → `streaming` section.
/// Controls progressive per-cluster scan result emission (TDS-198, TDS-199, TDS-200).
///
/// All values are named constants — no magic numbers (TDS-103).
enum StreamingConfig {
    /// Whether progressive results are enabled at all.
    /// Source: `thresholds-v1.json` → `streaming.progressive_results_enabled`
    static let progressiveResultsEnabled: Bool = true

    /// Whether to emit on cluster finalized (vs. on batch complete).
    /// Source: `thresholds-v1.json` → `streaming.emit_on_cluster_finalized`
    static let emitOnClusterFinalized: Bool = true

    /// Minimum interval in milliseconds between successive UI emissions to
    /// prevent excessive view re-renders.
    /// Source: `thresholds-v1.json` → `streaming.min_emit_interval_ms`
    static let minEmitIntervalMs: Int = 150

    /// Number of assets per ingest sub-batch. Matches `AnalysisConfig.analysisBatchSize`.
    /// Source: `thresholds-v1.json` → `streaming.ingest_sub_batch_size`
    static let ingestSubBatchSize: Int = AnalysisConfig.analysisBatchSize
}

/// StoreKit product identifiers and the free-tier delete policy (see `DECISIONS.md`).
enum StoreConfig {
    static let monthlyID = "com.brijgupta.reclaim.monthly"
    static let annualID = "com.brijgupta.reclaim.annual"
    static let lifetimeID = "com.brijgupta.reclaim.lifetime"

    static var allProductIDs: [String] { [monthlyID, annualID, lifetimeID] }

    /// Number of free deletes before the paywall hard-gates bulk deletion.
    /// Set to 0 for a fully-gated paywall (no code changes elsewhere).
    static let freeDeleteQuota = 10
}
