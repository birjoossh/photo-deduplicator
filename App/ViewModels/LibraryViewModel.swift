import Foundation
import DedupEngine

/// Owns authorization state and the Year/Month/Week/Day bucket browser (issue 01), and is
/// the composition root for scans. Depends on `PhotoLibraryServicing` via DI.
@MainActor
final class LibraryViewModel: ObservableObject {
    @Published private(set) var authStatus: PhotoAuthStatus
    @Published private(set) var granularity: PhotoBucket.Granularity = .month
    @Published private(set) var monthBuckets: [PhotoBucket] = []
    @Published private(set) var yearBuckets: [PhotoBucket] = []
    @Published private(set) var weekBuckets: [PhotoBucket] = []
    @Published private(set) var dayBuckets: [PhotoBucket] = []
    @Published private(set) var isLoading = false

    // MARK: - Selection state (TASK-M1-008, TDS-195)
    // Selection is separate from analysis state — it persists across
    // granularity and zoom changes and is purely for browse + scan scoping.
    @Published private(set) var selectedAssetIDs: Set<String> = []

    let library: PhotoLibraryServicing
    let store: Store
    private let cache: AnalysisCaching?
    /// Optional persistent per-bucket metadata cache for fast launch hydration (TASK-M5-002,
    /// REQ-130, TDS-212). Nil means cache is unavailable; all paths degrade gracefully.
    private let metadataCache: (any BucketMetadataCaching)?
    private let useVision: Bool
    /// Observability sink threaded from AppModel (TASK-M3-005, TDS-125–TDS-136).
    private let analytics: any ObservabilityLogging

    private var allAssets: [AssetSummary] = []

    init(
        library: PhotoLibraryServicing,
        store: Store,
        cache: AnalysisCaching? = nil,
        metadataCache: (any BucketMetadataCaching)? = nil,
        useVision: Bool = true,
        analytics: any ObservabilityLogging = ObservabilityLogger()
    ) {
        self.library = library
        self.store = store
        self.cache = cache
        self.metadataCache = metadataCache
        self.useVision = useVision
        self.analytics = analytics
        self.authStatus = library.authorizationStatus
    }

    var buckets: [PhotoBucket] {
        switch granularity {
        case .day:   return dayBuckets
        case .week:  return weekBuckets
        case .month: return monthBuckets
        case .year:  return yearBuckets
        }
    }

    func setGranularity(_ g: PhotoBucket.Granularity) { granularity = g }

    func requestAccess() async {
        authStatus = await library.requestAuthorization()
        if authStatus == .authorized { await refresh() }
    }

    func refresh() async {
        authStatus = library.authorizationStatus
        guard authStatus == .authorized || authStatus == .limited else { return }
        isLoading = true
        defer { isLoading = false }

        // TASK-M5-002: Cache hydration (REQ-130, TDS-212, TDS-194).
        // Load cached asset summaries first so the grid renders immediately on launch
        // without waiting for PhotoKit to complete. The full fetch below will reconcile
        // and provide the authoritative final snapshot.
        if let metadataCache {
            let cached = await metadataCache.loadAll()
            if !cached.isEmpty {
                // Hydrate from cache BEFORE starting fetchAssetsIncrementally.
                // This guarantees that buckets appear in the UI immediately on re-launch
                // (TDS-212 temporal ordering: cache hydration precedes incremental reconcile).
                // The sequential flow here (await loadAll → applyBuckets → then fetchAssetsIncrementally)
                // is the structural guarantee for TDS-194's "fast initial display" contract.
                // Bucketing runs off-MainActor in computeBuckets (TASK-M5-003, TDS-213).
                let buckets = await Self.computeBuckets(from: cached, statusMap: bucketScanStatusMap)
                applyBuckets(buckets, assets: cached)
            }
        }

        // TASK-M4-006: Incremental loading — publish buckets as pages arrive so the
        // home grid shows thumbnails promptly instead of waiting for the full fetch.
        //
        // Threading strategy: `fetchAssetsIncrementally` calls `onPage` synchronously
        // (or from any thread). We collect pages in a lock-protected buffer so we can
        // update it from within the `@Sendable` closure without spawning an untracked
        // Task. After `fetchAssetsIncrementally` returns all pages are in the buffer and
        // we do a single authoritative MainActor publish.
        //
        // Mid-page UI updates: each `onPage` call also dispatches to MainActor for an
        // incremental snapshot, giving the user early thumbnail rows. These dispatches
        // are fire-and-forget; the final pass below is authoritative.
        //
        // TASK-M5-003: Bucketing runs off-MainActor via computeBuckets (TDS-213, TDS-111).
        // Only the @Published assignments run on MainActor (applyBuckets).
        let collector = PageCollector()
        let statusMapSnapshot = bucketScanStatusMap   // capture before leaving MainActor

        await library.fetchAssetsIncrementally(pageSize: 200) { [collector] page in
            // Collect synchronously (lock-protected) so the page is visible after
            // fetchAssetsIncrementally returns, even if the Task below hasn't run yet.
            collector.add(page)
            // Also dispatch a MainActor snapshot for incremental row display.
            // Bucketing is done off-actor here (TDS-213).
            let snapshot = collector.snapshot
            let mapCopy = statusMapSnapshot
            Task { @MainActor [weak self] in
                guard let self, !Task.isCancelled else { return }
                let buckets = await Self.computeBuckets(from: snapshot, statusMap: mapCopy)
                self.applyBuckets(buckets, assets: snapshot)
            }
        }

        // Authoritative final pass — guaranteed to have all pages because
        // fetchAssetsIncrementally has already returned and collector.add is synchronous.
        let finalSnapshot = collector.snapshot
        let finalBuckets = await Self.computeBuckets(from: finalSnapshot, statusMap: bucketScanStatusMap)
        applyBuckets(finalBuckets, assets: finalSnapshot)

        // TASK-M5-002: Persist the authoritative snapshot to the cache and prune
        // assets that are no longer in the live library (TDS-212).
        if let metadataCache {
            let liveIDs = Set(finalSnapshot.map(\.id))
            await metadataCache.store(finalSnapshot)
            await metadataCache.prune(keeping: liveIDs)
        }
    }

    /// Computes all four bucket arrays off the main actor (TASK-M5-003, TDS-213, TDS-111).
    /// Only CPU-bound Bucketing work — no @Published writes — so it is safe to run
    /// in a detached context. Returns a tuple consumed by `applyBuckets` on MainActor.
    private static func computeBuckets(
        from assets: [AssetSummary],
        statusMap: [String: (BucketScanStatus, Int64?)]
    ) async -> BucketSet {
        // Run the four Bucketing calls in a Task.detached so they execute off the
        // MainActor, even if this function is called from a @MainActor context (TDS-213).
        return await Task.detached(priority: .userInitiated) {
            let month = Bucketing.monthBuckets(from: assets).map { Self.applyStatusStatic($0, from: statusMap) }
            let year  = Bucketing.yearBuckets(from: assets).map  { Self.applyStatusStatic($0, from: statusMap) }
            let week  = Bucketing.weekBuckets(from: assets).map  { Self.applyStatusStatic($0, from: statusMap) }
            let day   = Bucketing.dayBuckets(from: assets).map   { Self.applyStatusStatic($0, from: statusMap) }
            return BucketSet(month: month, year: year, week: week, day: day)
        }.value
    }

    /// Applies precomputed bucket arrays to @Published vars. Must run on MainActor.
    private func applyBuckets(_ buckets: BucketSet, assets: [AssetSummary]) {
        allAssets = assets
        monthBuckets = buckets.month
        yearBuckets  = buckets.year
        weekBuckets  = buckets.week
        dayBuckets   = buckets.day
    }

    /// Static helper for off-actor use by `computeBuckets` (TDS-213).
    /// `nonisolated` so it can be called from the `Task.detached` body in `computeBuckets`
    /// without requiring MainActor isolation.
    nonisolated private static func applyStatusStatic(
        _ bucket: PhotoBucket,
        from map: [String: (BucketScanStatus, Int64?)]
    ) -> PhotoBucket {
        guard let (status, reclaimable) = map[bucket.id] else { return bucket }
        return bucket.withScanStatus(status, reclaimableBytes: reclaimable)
    }

    // MARK: - Bucket scan-status tracking (TASK-M4-002, TDS-204, REQ-047)

    /// In-memory map of bucketID → (status, reclaimableBytes) set by scan events.
    private var bucketScanStatusMap: [String: (BucketScanStatus, Int64?)] = [:]

    /// Called by scan view models (via callback) to update per-bucket scan status.
    /// Must be called on MainActor. Thread-safety is guaranteed by the @MainActor annotation.
    func updateBucketStatus(id: String, status: BucketScanStatus, reclaimable: Int64?) {
        bucketScanStatusMap[id] = (status, reclaimable)
        // Propagate to all bucket arrays so the UI updates immediately.
        monthBuckets = monthBuckets.map { $0.id == id ? $0.withScanStatus(status, reclaimableBytes: reclaimable) : $0 }
        yearBuckets  = yearBuckets.map  { $0.id == id ? $0.withScanStatus(status, reclaimableBytes: reclaimable) : $0 }
        weekBuckets  = weekBuckets.map  { $0.id == id ? $0.withScanStatus(status, reclaimableBytes: reclaimable) : $0 }
        dayBuckets   = dayBuckets.map   { $0.id == id ? $0.withScanStatus(status, reclaimableBytes: reclaimable) : $0 }
    }

    private func applyStatus(_ bucket: PhotoBucket, from map: [String: (BucketScanStatus, Int64?)]) -> PhotoBucket {
        guard let (status, reclaimable) = map[bucket.id] else { return bucket }
        return bucket.withScanStatus(status, reclaimableBytes: reclaimable)
    }

    /// Assets in a given bucket scope, in the bucket's stored order.
    func assets(in bucket: PhotoBucket) -> [AssetSummary] {
        let ids = Set(bucket.assetIDs)
        return allAssets.filter { ids.contains($0.id) }
    }

    // MARK: - Selection (TASK-M1-008, TDS-195)

    /// Toggle a single asset's selection state.
    func toggleAsset(_ id: String) {
        if selectedAssetIDs.contains(id) {
            selectedAssetIDs.remove(id)
        } else {
            selectedAssetIDs.insert(id)
        }
    }

    /// Toggle all assets in a bucket: if all are selected, deselect all; otherwise select all.
    func toggleBucket(_ bucket: PhotoBucket) {
        let bucketIDs = Set(bucket.assetIDs)
        if bucketIDs.isSubset(of: selectedAssetIDs) {
            selectedAssetIDs.subtract(bucketIDs)
        } else {
            selectedAssetIDs.formUnion(bucketIDs)
        }
    }

    var selectedCount: Int { selectedAssetIDs.count }

    /// Clears all selections.
    func clearSelection() { selectedAssetIDs.removeAll() }

    // MARK: - Engine

    /// Builds the analysis engine wired to the live PhotoKit + Vision + cache.
    func makeEngine() -> AnalysisEngine {
        let loader = LibraryThumbnailLoader(library: library)
        let printer: FeaturePrinting? = useVision
            ? VisionFeaturePrinter(loadImage: { [library] id in
                await library.loadDisplayThumbnail(for: id, maxDimension: Int(AnalysisConfig.thumbnailMaxDimension))
            })
            : nil
        return AnalysisEngine(thumbnailLoader: loader, featurePrinter: printer, cache: cache)
    }

    /// Creates a scan view model scoped to the given assets, optionally bound to a bucket.
    /// When `bucketID` is provided, the VM updates per-bucket scan status via callback.
    func makeScanViewModel(for assets: [AssetSummary], bucketID: String? = nil) -> ScanViewModel {
        var onBucketStatusChange: (@MainActor (String, BucketScanStatus, Int64?) -> Void)?
        if bucketID != nil {
            onBucketStatusChange = { [weak self] id, status, reclaimable in
                self?.updateBucketStatus(id: id, status: status, reclaimable: reclaimable)
            }
        }
        return ScanViewModel(
            assets: assets,
            engine: makeEngine(),
            library: library,
            store: store,
            analytics: analytics,
            bucketID: bucketID,
            onBucketStatusChange: onBucketStatusChange
        )
    }
}

/// Value type carrying the four computed bucket arrays (TASK-M5-003, TDS-213).
/// Produced off-MainActor by `computeBuckets` and consumed on MainActor by `applyBuckets`.
struct BucketSet: Sendable {
    let month: [PhotoBucket]
    let year:  [PhotoBucket]
    let week:  [PhotoBucket]
    let day:   [PhotoBucket]
}

/// Thread-safe page collector for incremental asset fetching (TASK-M4-006).
/// Uses NSLock so that `add` and `snapshot` can be called synchronously from
/// within a `@Sendable` closure without needing an `await`.  This avoids the
/// race where `fetchAssetsIncrementally` returns before actor-isolated `add`
/// calls have been scheduled.
final class PageCollector: @unchecked Sendable {
    private var assets: [AssetSummary] = []
    private let lock = NSLock()

    func add(_ page: [AssetSummary]) {
        lock.withLock { assets.append(contentsOf: page) }
    }

    var snapshot: [AssetSummary] {
        lock.withLock { assets }
    }
}

/// Adapts `PhotoLibraryServicing` to the engine's `ThumbnailLoading`.
struct LibraryThumbnailLoader: ThumbnailLoading {
    let library: PhotoLibraryServicing
    func grayscaleThumbnail(for id: String) async -> GrayscaleImage? {
        await library.loadGrayscaleThumbnail(for: id, maxDimension: Int(AnalysisConfig.thumbnailMaxDimension))
    }
}
