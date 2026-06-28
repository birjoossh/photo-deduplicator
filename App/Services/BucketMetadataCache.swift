import Foundation
import SwiftData

// MARK: - Protocol (TDS-212, REQ-130)

/// Protocol for persistent per-bucket asset metadata caching.
///
/// This is SEPARATE from `AnalysisCaching` (which caches dHash / quality / feature
/// prints). The two protocols — and their backing ModelContainers — must NEVER share
/// a store (TDS-110). `BucketMetadataCaching` caches browse metadata (`AssetSummary`
/// fields); `AnalysisCaching` caches analysis artefacts.
protocol BucketMetadataCaching: AnyObject, Sendable {
    /// Returns all persisted `AssetSummary` rows from the cache.
    /// Called on launch to provide an immediate snapshot before PhotoKit fetch begins.
    func loadAll() async -> [AssetSummary]

    /// Upserts the given summaries into the cache by `localIdentifier`.
    func store(_ summaries: [AssetSummary]) async

    /// Removes rows whose `localIdentifier` is not in `liveIDs`.
    /// Call after a full PhotoKit fetch to prune deleted assets (TDS-212).
    func prune(keeping liveIDs: Set<String>) async

    /// Refreshes mutable metadata fields (`modificationDate`, `byteSize`,
    /// `pixelWidth`, `pixelHeight`) for rows that already exist in the cache.
    /// Rows not in the cache are ignored (use `store(_:)` to insert new rows).
    func update(_ summaries: [AssetSummary]) async

    /// Returns the current number of cached rows.
    func count() async -> Int
}

// MARK: - Actor implementation

/// SwiftData-backed implementation of `BucketMetadataCaching`.
///
/// Uses a SEPARATE `ModelContainer` named "ReclaimBrowserMetadata" — distinct from
/// "ReclaimAnalysis" used by `AnalysisCache` (TDS-110). The two containers must never
/// register each other's model types.
///
/// The `actor` keyword ensures `ModelContext` is confined to one isolation domain,
/// matching the pattern established by `AnalysisCache`.
actor BucketMetadataCache: BucketMetadataCaching {
    private let container: ModelContainer
    private var context: ModelContext

    /// Production store on disk in Application Support.
    init() throws {
        let config = ModelConfiguration("ReclaimBrowserMetadata", isStoredInMemoryOnly: false)
        self.container = try ModelContainer(for: CachedAssetSummary.self, configurations: config)
        self.context = ModelContext(container)
    }

    /// In-memory store for tests — does not touch the disk.
    init(inMemory: Bool) throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: inMemory)
        self.container = try ModelContainer(for: CachedAssetSummary.self, configurations: config)
        self.context = ModelContext(container)
    }

    // MARK: BucketMetadataCaching

    func loadAll() async -> [AssetSummary] {
        let descriptor = FetchDescriptor<CachedAssetSummary>()
        guard let rows = try? context.fetch(descriptor) else { return [] }
        return rows.map { $0.toAssetSummary() }
    }

    func store(_ summaries: [AssetSummary]) async {
        guard !summaries.isEmpty else { return }
        for summary in summaries {
            let id = summary.id
            let descriptor = FetchDescriptor<CachedAssetSummary>(
                predicate: #Predicate { $0.localIdentifier == id }
            )
            if let existing = try? context.fetch(descriptor).first {
                // Update mutable fields (upsert by localIdentifier).
                existing.modificationDate = summary.modificationDate
                existing.byteSize = summary.byteSize
                existing.pixelWidth = summary.pixelWidth
                existing.pixelHeight = summary.pixelHeight
                existing.isScreenshot = summary.isScreenshot
                existing.burstID = summary.burstID
            } else {
                context.insert(CachedAssetSummary(from: summary))
            }
        }
        try? context.save()
    }

    func prune(keeping liveIDs: Set<String>) async {
        let descriptor = FetchDescriptor<CachedAssetSummary>()
        guard let rows = try? context.fetch(descriptor) else { return }
        for row in rows where !liveIDs.contains(row.localIdentifier) {
            context.delete(row)
        }
        try? context.save()
    }

    func update(_ summaries: [AssetSummary]) async {
        guard !summaries.isEmpty else { return }
        for summary in summaries {
            let id = summary.id
            let descriptor = FetchDescriptor<CachedAssetSummary>(
                predicate: #Predicate { $0.localIdentifier == id }
            )
            guard let existing = try? context.fetch(descriptor).first else { continue }
            existing.modificationDate = summary.modificationDate
            existing.byteSize = summary.byteSize
            existing.pixelWidth = summary.pixelWidth
            existing.pixelHeight = summary.pixelHeight
        }
        try? context.save()
    }

    func count() async -> Int {
        (try? context.fetchCount(FetchDescriptor<CachedAssetSummary>())) ?? 0
    }
}
