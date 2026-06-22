import XCTest
@testable import Reclaim

final class SwiftDataCacheTests: XCTestCase {

    private func entry(_ id: String, mod: TimeInterval, hash: UInt64 = 42, quality: Double = 1.0) -> CachedAnalysis {
        CachedAnalysis(id: id, dHash: hash, quality: quality, featurePrintData: nil,
                       junkFlags: 0, modificationDate: Date(timeIntervalSinceReferenceDate: mod))
    }

    func testStoreAndFetchByIdentifier() async throws {
        let cache = try AnalysisCache(inMemory: true)
        await cache.store([entry("x", mod: 1, hash: 7), entry("y", mod: 2, hash: 9)])

        let rows = await cache.cached(for: ["x", "y", "z"])
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows["x"]?.dHash, 7)
        XCTAssertEqual(rows["y"]?.dHash, 9)
        XCTAssertNil(rows["z"])
    }

    func testUpsertUpdatesExistingRow() async throws {
        let cache = try AnalysisCache(inMemory: true)
        await cache.store([entry("x", mod: 1, hash: 7, quality: 0.1)])
        await cache.store([entry("x", mod: 5, hash: 8, quality: 0.9)])

        let rows = await cache.cached(for: ["x"])
        let count = await cache.count()
        XCTAssertEqual(count, 1, "no duplicate row for same identifier")
        XCTAssertEqual(rows["x"]?.dHash, 8)
        XCTAssertEqual(rows["x"]?.quality ?? 0, 0.9, accuracy: 0.0001)
    }

    func testPruneRemovesAssetsNoLongerInLibrary() async throws {
        let cache = try AnalysisCache(inMemory: true)
        await cache.store([entry("keep", mod: 1), entry("gone", mod: 1)])
        await cache.prune(keeping: ["keep"])
        let rows = await cache.cached(for: ["keep", "gone"])
        XCTAssertNotNil(rows["keep"])
        XCTAssertNil(rows["gone"])
    }

    func testDHashBitPatternRoundTripsHighValue() throws {
        // Ensure UInt64 ↔ Int storage survives the high bit.
        let model = AssetAnalysis(localIdentifier: "z", dHash: .max, qualityScore: 0, modificationDate: .now)
        XCTAssertEqual(model.dHash, .max)
    }

    func testIsFreshTracksModificationDate() {
        let asset = Fixtures.asset("a", modified: 100)
        let fresh = AssetAnalysis(localIdentifier: "a", dHash: 1, qualityScore: 0,
                                  modificationDate: asset.modificationDate)
        XCTAssertTrue(fresh.isFresh(for: asset))
        let stale = AssetAnalysis(localIdentifier: "a", dHash: 1, qualityScore: 0,
                                  modificationDate: asset.modificationDate.addingTimeInterval(1))
        XCTAssertFalse(stale.isFresh(for: asset))
    }
}
