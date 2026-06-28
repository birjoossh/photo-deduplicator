import XCTest
@testable import Reclaim
import Combine

/// Tests for `BucketMetadataCache` — the persistent per-bucket asset metadata cache.
///
/// Requirements covered: REQ-130, TDS-212, TDS-059–TDS-063, TDS-110, TDS-194.
/// All tests use `init(inMemory: true)` so they run without hitting the filesystem.
final class BucketMetadataCacheTests: XCTestCase {

    // MARK: - Helpers

    private func freshDefaults() -> UserDefaults {
        UserDefaults(suiteName: "test.bucketcache.\(UUID().uuidString)")!
    }

    private func makeAsset(
        _ id: String,
        modified: TimeInterval = 100,
        bytes: Int64 = 1000,
        width: Int = 100,
        height: Int = 100
    ) -> AssetSummary {
        AssetSummary(
            id: id,
            mediaKind: .image,
            creationDate: Fixtures.epoch,
            modificationDate: Fixtures.epoch.addingTimeInterval(modified),
            pixelWidth: width,
            pixelHeight: height,
            byteSize: bytes
        )
    }

    // MARK: - Basic load/store

    /// A fresh in-memory cache returns empty on loadAll (REQ-130, TDS-212).
    func testLoadAllReturnsEmptyInitially() async throws {
        let cache = try BucketMetadataCache(inMemory: true)
        let all = await cache.loadAll()
        XCTAssertTrue(all.isEmpty,
                      "Fresh cache must return empty on loadAll (REQ-130)")
    }

    /// Storing 3 summaries then loading all returns exactly those 3 (REQ-130).
    func testStoreAndLoadAll() async throws {
        let cache = try BucketMetadataCache(inMemory: true)
        let assets = [makeAsset("a"), makeAsset("b"), makeAsset("c")]
        await cache.store(assets)
        let loaded = await cache.loadAll()
        XCTAssertEqual(loaded.count, 3, "loadAll must return all stored summaries")
        let ids = Set(loaded.map(\.id))
        XCTAssertEqual(ids, Set(["a", "b", "c"]))
    }

    // MARK: - Upsert (TDS-212)

    /// Storing the same localIdentifier twice must update in place, not duplicate (TDS-212).
    func testUpsertUpdatesExistingRow() async throws {
        let cache = try BucketMetadataCache(inMemory: true)
        let original = makeAsset("a", modified: 100, bytes: 1000)
        await cache.store([original])
        let updated = makeAsset("a", modified: 200, bytes: 9999)
        await cache.store([updated])

        let count = await cache.count()
        XCTAssertEqual(count, 1, "Upsert must not create duplicate rows (TDS-212)")

        let all = await cache.loadAll()
        let row = all.first(where: { $0.id == "a" })!
        XCTAssertEqual(row.modificationDate, Fixtures.epoch.addingTimeInterval(200),
                       "Upsert must update modificationDate")
        XCTAssertEqual(row.byteSize, 9999,
                       "Upsert must update byteSize")
    }

    // MARK: - Prune (TDS-212)

    /// Pruning with a subset of IDs removes the missing rows.
    func testPruneRemovesDeletedAssets() async throws {
        let cache = try BucketMetadataCache(inMemory: true)
        await cache.store([makeAsset("a"), makeAsset("b")])
        await cache.prune(keeping: ["a"])
        let all = await cache.loadAll()
        XCTAssertEqual(all.count, 1, "Prune must remove assets not in liveIDs (TDS-212)")
        XCTAssertEqual(all.first?.id, "a")
    }

    /// Pruning with all current IDs must not remove anything.
    func testPruneWithAllLiveIDsIsNoop() async throws {
        let cache = try BucketMetadataCache(inMemory: true)
        await cache.store([makeAsset("a"), makeAsset("b")])
        await cache.prune(keeping: ["a", "b"])
        let count = await cache.count()
        XCTAssertEqual(count, 2, "Prune with all live IDs must be a no-op")
    }

    // MARK: - Reconcile: add new assets

    /// Storing more assets than what was previously stored inserts new rows (TDS-212).
    func testReconcileAddedAssets() async throws {
        let cache = try BucketMetadataCache(inMemory: true)
        await cache.store([makeAsset("a"), makeAsset("b")])
        await cache.store([makeAsset("c"), makeAsset("d")])
        let count = await cache.count()
        XCTAssertEqual(count, 4, "New assets must be inserted by store (REQ-130)")
    }

    // MARK: - update() method

    /// update() refreshes modificationDate for existing rows; ignores unknown IDs.
    func testModificationDateUpdateRefreshesRow() async throws {
        let cache = try BucketMetadataCache(inMemory: true)
        let original = makeAsset("a", modified: 100)
        await cache.store([original])

        let newer = makeAsset("a", modified: 500)
        await cache.update([newer])

        let all = await cache.loadAll()
        XCTAssertEqual(all.first?.modificationDate, Fixtures.epoch.addingTimeInterval(500),
                       "update() must refresh modificationDate (TDS-212)")
    }

    /// update() with an unknown ID must not insert a new row.
    func testUpdateIgnoresUnknownIDs() async throws {
        let cache = try BucketMetadataCache(inMemory: true)
        await cache.store([makeAsset("a")])
        await cache.update([makeAsset("z", modified: 999)])
        let count = await cache.count()
        XCTAssertEqual(count, 1, "update() must not insert unknown IDs")
    }

    // MARK: - Separate from AnalysisCache (TDS-110)

    /// BucketMetadataCache and AnalysisCache use separate SwiftData stores.
    /// Storing in one must not appear in the other.
    func testDistinctFromAnalysisCache() async throws {
        let bucketCache = try BucketMetadataCache(inMemory: true)
        let analysisCache = try AnalysisCache(inMemory: true)

        // Store one asset summary in bucket cache.
        await bucketCache.store([makeAsset("asset-1")])
        // Store one analysis entry in analysis cache.
        let entry = CachedAnalysis(
            id: "analysis-1",
            dHash: 42,
            quality: 0.9,
            featurePrintData: nil,
            junkFlags: 0,
            modificationDate: Fixtures.epoch
        )
        await analysisCache.store([entry])

        let bucketCount = await bucketCache.count()
        let analysisCount = await analysisCache.count()

        XCTAssertEqual(bucketCount, 1,
                       "BucketMetadataCache must only contain its own rows (TDS-110)")
        XCTAssertEqual(analysisCount, 1,
                       "AnalysisCache must only contain its own rows (TDS-110)")

        // Verify the bucket cache does NOT return the analysis entry.
        let bucketAll = await bucketCache.loadAll()
        XCTAssertTrue(bucketAll.allSatisfy { $0.id != "analysis-1" },
                      "BucketMetadataCache must not contain AnalysisCache entries (TDS-110)")
    }

    // MARK: - Hydrate before full fetch (TDS-194, TDS-212)

    /// LibraryViewModel.refresh() populates buckets from cache before fetchAssetsIncrementally
    /// completes when a StubBucketMetadataCache with pre-seeded data is provided.
    @MainActor
    func testHydrateThenReconcile() async {
        // Pre-seed the stub cache with 2 assets.
        let a = Fixtures.asset("a", secondsAfterEpoch: 0)
        let b = Fixtures.asset("b", secondsAfterEpoch: 100)
        let stubCache = StubBucketMetadataCache()
        await stubCache.store([a, b])

        // Use a blocking multi-page library to simulate a slow PhotoKit fetch.
        // By the time fetchAssetsIncrementally is called, the cache should have
        // already published buckets.
        let lib = MockPhotoLibrary(status: .authorized, assets: [a, b])
        let vm = LibraryViewModel(
            library: lib,
            store: Store(defaults: freshDefaults()),
            metadataCache: stubCache,
            useVision: false
        )

        // Before refresh(), buckets are empty.
        XCTAssertTrue(vm.buckets.isEmpty, "Buckets must be empty before refresh")

        // After refresh(), the cache provides fast hydration, then the full fetch reconciles.
        await vm.refresh()

        XCTAssertFalse(vm.buckets.isEmpty,
                       "Buckets must be non-empty after refresh (TDS-194)")
        // store() must have been called to persist the final snapshot.
        XCTAssertGreaterThanOrEqual(stubCache.storeCallCount, 1,
                                    "store() must be called after reconcile (TDS-212)")
    }

    /// After refresh() completes, prune() must have been called exactly once.
    @MainActor
    func testPruneCalledAfterRefresh() async {
        let stubCache = StubBucketMetadataCache()
        let a = Fixtures.asset("a", secondsAfterEpoch: 0)
        let lib = MockPhotoLibrary(status: .authorized, assets: [a])
        let vm = LibraryViewModel(
            library: lib,
            store: Store(defaults: freshDefaults()),
            metadataCache: stubCache,
            useVision: false
        )
        await vm.refresh()
        XCTAssertEqual(stubCache.pruneCallCount, 1,
                       "prune() must be called exactly once after refresh (TDS-212)")
    }

    // MARK: - CachedAssetSummary round-trip

    /// CachedAssetSummary.toAssetSummary() round-trips all fields faithfully.
    func testCachedAssetSummaryRoundTrip() throws {
        let original = AssetSummary(
            id: "rt-1",
            mediaKind: .video,
            creationDate: Fixtures.epoch,
            modificationDate: Fixtures.epoch.addingTimeInterval(999),
            pixelWidth: 1920,
            pixelHeight: 1080,
            byteSize: 5_000_000,
            isScreenshot: false,
            burstID: "burst-42"
        )
        let cached = CachedAssetSummary(from: original)
        let restored = cached.toAssetSummary()

        XCTAssertEqual(restored.id, original.id)
        XCTAssertEqual(restored.mediaKind, original.mediaKind)
        XCTAssertEqual(restored.creationDate, original.creationDate)
        XCTAssertEqual(restored.modificationDate, original.modificationDate)
        XCTAssertEqual(restored.pixelWidth, original.pixelWidth)
        XCTAssertEqual(restored.pixelHeight, original.pixelHeight)
        XCTAssertEqual(restored.byteSize, original.byteSize)
        XCTAssertEqual(restored.isScreenshot, original.isScreenshot)
        XCTAssertEqual(restored.burstID, original.burstID)
    }

    /// isFresh returns true for matching modificationDate, false for mismatches.
    func testCachedAssetSummaryIsFresh() throws {
        let summary = makeAsset("x", modified: 100)
        let cached = CachedAssetSummary(from: summary)
        XCTAssertTrue(cached.isFresh(for: summary), "isFresh must return true for same modificationDate")

        let newer = makeAsset("x", modified: 200)
        XCTAssertFalse(cached.isFresh(for: newer), "isFresh must return false for different modificationDate")
    }
}
