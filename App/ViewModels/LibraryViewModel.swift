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
    private let useVision: Bool
    /// Observability sink threaded from AppModel (TASK-M3-005, TDS-125–TDS-136).
    private let analytics: any ObservabilityLogging

    private var allAssets: [AssetSummary] = []

    init(
        library: PhotoLibraryServicing,
        store: Store,
        cache: AnalysisCaching? = nil,
        useVision: Bool = true,
        analytics: any ObservabilityLogging = ObservabilityLogger()
    ) {
        self.library = library
        self.store = store
        self.cache = cache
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
        let collector = PageCollector()

        await library.fetchAssetsIncrementally(pageSize: 200) { [collector] page in
            // Collect synchronously (lock-protected) so the page is visible after
            // fetchAssetsIncrementally returns, even if the Task below hasn't run yet.
            collector.add(page)
            // Also dispatch a MainActor snapshot for incremental row display.
            let snapshot = collector.snapshot
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.applySnapshot(snapshot)
            }
        }

        // Authoritative final pass — guaranteed to have all pages because
        // fetchAssetsIncrementally has already returned and collector.add is synchronous.
        let finalSnapshot = collector.snapshot
        applySnapshot(finalSnapshot)
        allAssets = finalSnapshot
    }

    /// Apply a full assets snapshot to all bucket arrays, preserving scan statuses.
    private func applySnapshot(_ assets: [AssetSummary]) {
        let statusMap = bucketScanStatusMap
        allAssets = assets
        monthBuckets = Bucketing.monthBuckets(from: assets).map { applyStatus($0, from: statusMap) }
        yearBuckets  = Bucketing.yearBuckets(from: assets).map  { applyStatus($0, from: statusMap) }
        weekBuckets  = Bucketing.weekBuckets(from: assets).map  { applyStatus($0, from: statusMap) }
        dayBuckets   = Bucketing.dayBuckets(from: assets).map   { applyStatus($0, from: statusMap) }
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
