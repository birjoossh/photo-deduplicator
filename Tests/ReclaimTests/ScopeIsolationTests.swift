import XCTest
@testable import Reclaim

/// Verifies bucket-scoped fetch isolation (TASK-M1-003).
/// REQ-048; TDS-055, TDS-064, TDS-068.
///
/// The core guarantee: assets NOT in the selected bucket must NEVER appear in
/// the scoped result returned by `LibraryViewModel.assets(in:)`.
@MainActor
final class ScopeIsolationTests: XCTestCase {

    // MARK: - Helpers

    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        var comps = DateComponents()
        comps.year = y; comps.month = m; comps.day = d; comps.hour = 12
        return utc.date(from: comps)!
    }

    private func makeAsset(_ id: String, year: Int, month: Int, day: Int = 1) -> AssetSummary {
        AssetSummary(
            id: id,
            mediaKind: .image,
            creationDate: date(year, month, day),
            modificationDate: date(year, month, day),
            pixelWidth: 100,
            pixelHeight: 100,
            byteSize: 1000
        )
    }

    // MARK: - TASK-M1-003: Scope isolation via LibraryViewModel.assets(in:)

    /// Assets outside the target bucket must be excluded from the scoped result.
    func testAssetOutsideBucketIsExcluded() async {
        let inBucket  = makeAsset("in-1",  year: 2026, month: 6)
        let outBucket = makeAsset("out-1", year: 2025, month: 1)

        let lib = MockPhotoLibrary(status: .authorized, assets: [inBucket, outBucket])
        let store = Store(defaults: freshDefaults())
        let vm = LibraryViewModel(library: lib, store: store, cache: nil, useVision: false)
        await vm.refresh()

        // Find the June 2026 month bucket
        guard let june2026 = vm.monthBuckets.first(where: { $0.id == "2026-06" }) else {
            XCTFail("Expected a June 2026 bucket after refresh")
            return
        }

        let scoped = vm.assets(in: june2026)

        // Only "in-1" should appear — "out-1" belongs to a different bucket
        XCTAssertEqual(scoped.map(\.id), ["in-1"])
        XCTAssertFalse(scoped.map(\.id).contains("out-1"), "Out-of-scope asset must not appear")
    }

    /// Multiple assets across multiple buckets — scoped fetch never leaks across buckets.
    func testMultipleBucketsNeverLeakAcrossScope() async {
        let a1 = makeAsset("a1", year: 2026, month: 6, day: 1)
        let a2 = makeAsset("a2", year: 2026, month: 6, day: 15)
        let b1 = makeAsset("b1", year: 2026, month: 5, day: 10)
        let b2 = makeAsset("b2", year: 2025, month: 12, day: 31)

        let lib = MockPhotoLibrary(status: .authorized, assets: [a1, a2, b1, b2])
        let store = Store(defaults: freshDefaults())
        let vm = LibraryViewModel(library: lib, store: store, cache: nil, useVision: false)
        await vm.refresh()

        // June 2026 bucket should only return a1, a2
        guard let june2026 = vm.monthBuckets.first(where: { $0.id == "2026-06" }) else {
            XCTFail("Expected a June 2026 bucket")
            return
        }
        let juneAssets = vm.assets(in: june2026)
        let juneIDs = Set(juneAssets.map(\.id))
        XCTAssertEqual(juneIDs, ["a1", "a2"])
        XCTAssertFalse(juneIDs.contains("b1"), "May 2026 asset must not leak into June scope")
        XCTAssertFalse(juneIDs.contains("b2"), "Dec 2025 asset must not leak into June scope")

        // May 2026 bucket should only return b1
        guard let may2026 = vm.monthBuckets.first(where: { $0.id == "2026-05" }) else {
            XCTFail("Expected a May 2026 bucket")
            return
        }
        let mayAssets = vm.assets(in: may2026)
        XCTAssertEqual(mayAssets.map(\.id), ["b1"])
        XCTAssertFalse(mayAssets.map(\.id).contains("a1"), "June 2026 asset must not appear in May scope")
    }

    /// Year-granularity bucket scoping also excludes out-of-year assets.
    func testYearBucketScopeExcludesOtherYears() async {
        let y2026a = makeAsset("2026a", year: 2026, month: 3)
        let y2026b = makeAsset("2026b", year: 2026, month: 9)
        let y2025  = makeAsset("2025",  year: 2025, month: 6)

        let lib = MockPhotoLibrary(status: .authorized, assets: [y2026a, y2026b, y2025])
        let store = Store(defaults: freshDefaults())
        let vm = LibraryViewModel(library: lib, store: store, cache: nil, useVision: false)
        await vm.refresh()

        guard let year2026 = vm.yearBuckets.first(where: { $0.id == "2026" }) else {
            XCTFail("Expected a 2026 year bucket")
            return
        }
        let scoped = vm.assets(in: year2026)
        let scopedIDs = Set(scoped.map(\.id))
        XCTAssertEqual(scopedIDs, ["2026a", "2026b"])
        XCTAssertFalse(scopedIDs.contains("2025"), "2025 asset must not appear in 2026 year scope")
    }

    // MARK: - MockPhotoLibrary fetchAssets(withIdentifiers:) scope isolation

    /// `fetchAssets(withIdentifiers:)` must only return assets whose IDs were requested.
    func testFetchWithIdentifiersReturnOnlyRequestedIDs() async {
        let a = Fixtures.asset("a")
        let b = Fixtures.asset("b")
        let c = Fixtures.asset("c")
        let lib = MockPhotoLibrary(status: .authorized, assets: [a, b, c])

        // Request only "a" and "c"
        let result = await lib.fetchAssets(withIdentifiers: ["a", "c"])
        let resultIDs = result.map(\.id).sorted()
        XCTAssertEqual(resultIDs, ["a", "c"])
        XCTAssertFalse(result.map(\.id).contains("b"), "Non-requested asset 'b' must not appear")
    }

    /// Requesting no identifiers must return an empty result.
    func testFetchWithEmptyIdentifiersReturnsEmpty() async {
        let lib = MockPhotoLibrary(
            status: .authorized,
            assets: [Fixtures.asset("x"), Fixtures.asset("y")]
        )
        let result = await lib.fetchAssets(withIdentifiers: [])
        XCTAssertTrue(result.isEmpty, "Empty identifier list must produce empty result")
    }

    /// Requesting IDs that do not exist in the library must return empty.
    func testFetchWithNonExistentIDsReturnsEmpty() async {
        let lib = MockPhotoLibrary(status: .authorized, assets: [Fixtures.asset("real")])
        let result = await lib.fetchAssets(withIdentifiers: ["ghost-1", "ghost-2"])
        XCTAssertTrue(result.isEmpty, "Non-existent IDs must return empty result")
    }

    // MARK: - Private helpers

    private func freshDefaults() -> UserDefaults {
        let suite = "test.scope.\(UUID().uuidString)"
        return UserDefaults(suiteName: suite)!
    }
}
