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
        let assets = await library.fetchAssets()
        allAssets = assets
        monthBuckets = Bucketing.monthBuckets(from: assets)
        yearBuckets = Bucketing.yearBuckets(from: assets)
        weekBuckets = Bucketing.weekBuckets(from: assets)
        dayBuckets = Bucketing.dayBuckets(from: assets)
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

    /// Creates a scan view model scoped to the given assets.
    func makeScanViewModel(for assets: [AssetSummary]) -> ScanViewModel {
        ScanViewModel(assets: assets, engine: makeEngine(), library: library, store: store, analytics: analytics)
    }
}

/// Adapts `PhotoLibraryServicing` to the engine's `ThumbnailLoading`.
struct LibraryThumbnailLoader: ThumbnailLoading {
    let library: PhotoLibraryServicing
    func grayscaleThumbnail(for id: String) async -> GrayscaleImage? {
        await library.loadGrayscaleThumbnail(for: id, maxDimension: Int(AnalysisConfig.thumbnailMaxDimension))
    }
}
