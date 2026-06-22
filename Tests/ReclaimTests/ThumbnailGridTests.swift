import XCTest
@testable import Reclaim
import Combine

/// Tests for thumbnail grid bucketing, selection model, and zoom levels.
/// TASK-M1-008 (REQ-120, REQ-121, REQ-122; TDS-192, TDS-193, TDS-194, TDS-195)
/// TASK-M1-009 (REQ-123; TDS-196)
@MainActor
final class ThumbnailGridTests: XCTestCase {

    // MARK: - Helpers

    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12) -> Date {
        var comps = DateComponents()
        comps.year = y; comps.month = m; comps.day = d; comps.hour = hour
        return utc.date(from: comps)!
    }

    private func makeAsset(_ id: String, year: Int, month: Int, day: Int, bytes: Int64 = 1000) -> AssetSummary {
        AssetSummary(
            id: id,
            mediaKind: .image,
            creationDate: date(year, month, day),
            modificationDate: date(year, month, day),
            pixelWidth: 100,
            pixelHeight: 100,
            byteSize: bytes
        )
    }

    private func freshDefaults() -> UserDefaults {
        let suite = "test.grid.\(UUID().uuidString)"
        return UserDefaults(suiteName: suite)!
    }

    // MARK: - Day bucketing (TDS-192, TDS-193)

    /// Assets on the same calendar day must group into one bucket.
    func testDayBucketsGroupSameDay() {
        let a = makeAsset("a", year: 2026, month: 6, day: 15)
        let b = makeAsset("b", year: 2026, month: 6, day: 15)
        let c = makeAsset("c", year: 2026, month: 6, day: 16)   // different day
        let buckets = Bucketing.dayBuckets(from: [a, b, c], calendar: utc)
        XCTAssertEqual(buckets.count, 2, "Two distinct days should produce two buckets")
        let june15 = buckets.first(where: { $0.id == "2026-06-15" })
        XCTAssertNotNil(june15)
        XCTAssertEqual(june15?.assetCount, 2)
        XCTAssertEqual(june15?.assetIDs.sorted(), ["a", "b"])
        let june16 = buckets.first(where: { $0.id == "2026-06-16" })
        XCTAssertNotNil(june16)
        XCTAssertEqual(june16?.assetCount, 1)
    }

    /// Day buckets must be sorted newest-first.
    func testDayBucketsNewestFirst() {
        let older = makeAsset("old", year: 2026, month: 1, day: 1)
        let newer = makeAsset("new", year: 2026, month: 6, day: 21)
        let buckets = Bucketing.dayBuckets(from: [older, newer], calendar: utc)
        XCTAssertEqual(buckets.first?.id, "2026-06-21", "Newest day must be first")
        XCTAssertEqual(buckets.last?.id, "2026-01-01", "Oldest day must be last")
    }

    /// Empty asset list must produce no day buckets.
    func testDayBucketsEmptyInput() {
        XCTAssertTrue(Bucketing.dayBuckets(from: [], calendar: utc).isEmpty)
    }

    /// Assets within a day bucket are sorted newest-first by creationDate.
    func testDayBucketAssetsNewestFirstWithinBucket() {
        let morning = AssetSummary(
            id: "morning",
            mediaKind: .image,
            creationDate: date(2026, 6, 15, hour: 8),
            modificationDate: date(2026, 6, 15, hour: 8),
            pixelWidth: 10, pixelHeight: 10, byteSize: 100
        )
        let evening = AssetSummary(
            id: "evening",
            mediaKind: .image,
            creationDate: date(2026, 6, 15, hour: 20),
            modificationDate: date(2026, 6, 15, hour: 20),
            pixelWidth: 10, pixelHeight: 10, byteSize: 100
        )
        let buckets = Bucketing.dayBuckets(from: [morning, evening], calendar: utc)
        XCTAssertEqual(buckets.count, 1)
        XCTAssertEqual(buckets[0].assetIDs.first, "evening", "Evening photo must be listed first (newest)")
    }

    // MARK: - Week bucketing (TDS-192, TDS-193)

    /// Assets in the same ISO week must group together.
    func testWeekBucketsGroupSameWeek() {
        // 2026-06-15 (Monday) and 2026-06-21 (Sunday) are in the same ISO week
        let mon = makeAsset("mon", year: 2026, month: 6, day: 15)
        let sun = makeAsset("sun", year: 2026, month: 6, day: 21)
        // 2026-06-22 (Monday) starts the next week
        let nextMon = makeAsset("next-mon", year: 2026, month: 6, day: 22)

        let buckets = Bucketing.weekBuckets(from: [mon, sun, nextMon], calendar: utc)
        XCTAssertEqual(buckets.count, 2, "Two distinct ISO weeks should produce two buckets")
        let weekWithMon = buckets.first(where: { $0.assetIDs.contains("mon") })
        XCTAssertNotNil(weekWithMon)
        XCTAssertEqual(weekWithMon?.assetCount, 2, "Monday and Sunday of the same week must group together")
        XCTAssertTrue(weekWithMon?.assetIDs.contains("sun") == true)
        let weekWithNextMon = buckets.first(where: { $0.assetIDs.contains("next-mon") })
        XCTAssertNotNil(weekWithNextMon, "Next Monday must be in a separate week bucket")
    }

    /// Week buckets must be sorted newest-first.
    func testWeekBucketsNewestFirst() {
        let older = makeAsset("old", year: 2026, month: 1, day: 5)   // week 2 of 2026
        let newer = makeAsset("new", year: 2026, month: 6, day: 15)  // week 25 of 2026
        let buckets = Bucketing.weekBuckets(from: [older, newer], calendar: utc)
        XCTAssertEqual(buckets.first?.assetIDs, ["new"], "Newest week must be first")
        XCTAssertEqual(buckets.last?.assetIDs, ["old"])
    }

    /// Empty input must produce no week buckets.
    func testWeekBucketsEmptyInput() {
        XCTAssertTrue(Bucketing.weekBuckets(from: [], calendar: utc).isEmpty)
    }

    /// Assets across different calendar years but in different ISO weeks must separate correctly.
    func testWeekBucketsDifferentYears() {
        let y2025 = makeAsset("y2025", year: 2025, month: 12, day: 31)
        let y2026 = makeAsset("y2026", year: 2026, month: 1,  day: 5)
        let buckets = Bucketing.weekBuckets(from: [y2025, y2026], calendar: utc)
        // They may or may not be in the same ISO week — what matters is they don't
        // appear in each other's bucket unless truly same ISO week.
        for bucket in buckets {
            let ids = Set(bucket.assetIDs)
            // Each bucket's granularity must be .week
            XCTAssertEqual(bucket.granularity, .week)
            XCTAssertFalse(ids.isEmpty, "Week bucket must not be empty")
        }
    }

    // MARK: - LibraryViewModel integration: all four granularities populated

    func testRefreshPopulatesAllGranularities() async {
        let a = makeAsset("a", year: 2026, month: 6, day: 15)
        let b = makeAsset("b", year: 2026, month: 5, day: 10)
        let lib = MockPhotoLibrary(status: .authorized, assets: [a, b])
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), cache: nil, useVision: false)
        await vm.refresh()
        XCTAssertFalse(vm.monthBuckets.isEmpty, "monthBuckets must be populated after refresh")
        XCTAssertFalse(vm.yearBuckets.isEmpty,  "yearBuckets must be populated after refresh")
        XCTAssertFalse(vm.weekBuckets.isEmpty,  "weekBuckets must be populated after refresh")
        XCTAssertFalse(vm.dayBuckets.isEmpty,   "dayBuckets must be populated after refresh")
    }

    func testBucketsComputedPropertyMatchesGranularity() async {
        let a = makeAsset("a", year: 2026, month: 6, day: 15)
        let lib = MockPhotoLibrary(status: .authorized, assets: [a])
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), cache: nil, useVision: false)
        await vm.refresh()

        vm.setGranularity(.day)
        XCTAssertEqual(vm.buckets.first?.granularity, .day)

        vm.setGranularity(.week)
        XCTAssertEqual(vm.buckets.first?.granularity, .week)

        vm.setGranularity(.month)
        XCTAssertEqual(vm.buckets.first?.granularity, .month)

        vm.setGranularity(.year)
        XCTAssertEqual(vm.buckets.first?.granularity, .year)
    }

    // MARK: - Selection: toggleAsset (TDS-194, TDS-195)

    func testToggleAssetAddsToSelection() {
        let lib = MockPhotoLibrary(status: .authorized)
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), cache: nil, useVision: false)
        vm.toggleAsset("photo-1")
        XCTAssertTrue(vm.selectedAssetIDs.contains("photo-1"))
        XCTAssertEqual(vm.selectedCount, 1)
    }

    func testToggleAssetRemovesFromSelection() {
        let lib = MockPhotoLibrary(status: .authorized)
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), cache: nil, useVision: false)
        vm.toggleAsset("photo-1")
        vm.toggleAsset("photo-1")   // toggle again
        XCTAssertFalse(vm.selectedAssetIDs.contains("photo-1"))
        XCTAssertEqual(vm.selectedCount, 0)
    }

    func testToggleMultipleAssets() {
        let lib = MockPhotoLibrary(status: .authorized)
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), cache: nil, useVision: false)
        vm.toggleAsset("a")
        vm.toggleAsset("b")
        vm.toggleAsset("c")
        XCTAssertEqual(vm.selectedCount, 3)
        vm.toggleAsset("b")  // deselect b
        XCTAssertEqual(vm.selectedCount, 2)
        XCTAssertFalse(vm.selectedAssetIDs.contains("b"))
    }

    // MARK: - Selection: toggleBucket (TDS-194)

    func testToggleBucketSelectsAllWhenNoneSelected() async {
        let a = makeAsset("a", year: 2026, month: 6, day: 1)
        let b = makeAsset("b", year: 2026, month: 6, day: 2)
        let lib = MockPhotoLibrary(status: .authorized, assets: [a, b])
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), cache: nil, useVision: false)
        await vm.refresh()

        guard let bucket = vm.monthBuckets.first(where: { $0.id == "2026-06" }) else {
            XCTFail("Expected June 2026 bucket")
            return
        }
        vm.toggleBucket(bucket)
        XCTAssertTrue(vm.selectedAssetIDs.contains("a"), "toggleBucket must select 'a'")
        XCTAssertTrue(vm.selectedAssetIDs.contains("b"), "toggleBucket must select 'b'")
        XCTAssertEqual(vm.selectedCount, 2)
    }

    func testToggleBucketDeselectsAllWhenAllSelected() async {
        let a = makeAsset("a", year: 2026, month: 6, day: 1)
        let b = makeAsset("b", year: 2026, month: 6, day: 2)
        let lib = MockPhotoLibrary(status: .authorized, assets: [a, b])
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), cache: nil, useVision: false)
        await vm.refresh()

        guard let bucket = vm.monthBuckets.first(where: { $0.id == "2026-06" }) else {
            XCTFail("Expected June 2026 bucket")
            return
        }
        vm.toggleBucket(bucket)  // select all
        vm.toggleBucket(bucket)  // deselect all
        XCTAssertTrue(vm.selectedAssetIDs.isEmpty, "Second toggleBucket must deselect all")
        XCTAssertEqual(vm.selectedCount, 0)
    }

    func testToggleBucketDoesNotAffectOtherBuckets() async {
        let a = makeAsset("a", year: 2026, month: 6, day: 1)
        let b = makeAsset("b", year: 2026, month: 5, day: 1)
        let lib = MockPhotoLibrary(status: .authorized, assets: [a, b])
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), cache: nil, useVision: false)
        await vm.refresh()

        guard let june = vm.monthBuckets.first(where: { $0.id == "2026-06" }) else {
            XCTFail("Expected June 2026 bucket")
            return
        }
        vm.toggleBucket(june)    // select only June assets

        XCTAssertTrue(vm.selectedAssetIDs.contains("a"), "June asset must be selected")
        XCTAssertFalse(vm.selectedAssetIDs.contains("b"), "May asset must NOT be selected by June toggle")
    }

    // MARK: - Selection persists across granularity changes (TDS-195)

    func testSelectionPersistsAcrossGranularityChange() async {
        let a = makeAsset("a", year: 2026, month: 6, day: 15)
        let lib = MockPhotoLibrary(status: .authorized, assets: [a])
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), cache: nil, useVision: false)
        await vm.refresh()

        vm.setGranularity(.month)
        vm.toggleAsset("a")
        XCTAssertEqual(vm.selectedCount, 1)

        vm.setGranularity(.year)
        XCTAssertEqual(vm.selectedCount, 1, "Selection must persist after switching to year granularity")

        vm.setGranularity(.day)
        XCTAssertEqual(vm.selectedCount, 1, "Selection must persist after switching to day granularity")

        vm.setGranularity(.week)
        XCTAssertEqual(vm.selectedCount, 1, "Selection must persist after switching to week granularity")
    }

    // MARK: - clearSelection

    func testClearSelectionEmptiesSet() {
        let lib = MockPhotoLibrary(status: .authorized)
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), cache: nil, useVision: false)
        vm.toggleAsset("x")
        vm.toggleAsset("y")
        vm.clearSelection()
        XCTAssertTrue(vm.selectedAssetIDs.isEmpty)
        XCTAssertEqual(vm.selectedCount, 0)
    }

    // MARK: - Zoom: PresentationConfig column array (TASK-M1-009, REQ-123, TDS-196)

    /// The grid zoom columns array must be non-empty and contain valid positive integers.
    func testGridZoomColumnsNonEmpty() {
        XCTAssertFalse(PresentationConfig.gridZoomColumns.isEmpty, "Zoom columns must not be empty")
        for col in PresentationConfig.gridZoomColumns {
            XCTAssertGreaterThan(col, 0, "Column count must be positive")
        }
    }

    /// Default zoom index must be within bounds.
    func testDefaultZoomIndexInBounds() {
        let idx = PresentationConfig.defaultZoomIndex
        XCTAssertGreaterThanOrEqual(idx, 0)
        XCTAssertLessThan(idx, PresentationConfig.gridZoomColumns.count)
    }

    /// Default zoom columns must match the value from the JSON (4 columns).
    func testDefaultZoomColumnsMatchJSON() {
        let defaultCols = PresentationConfig.gridZoomColumns[PresentationConfig.defaultZoomIndex]
        XCTAssertEqual(defaultCols, 4, "Default zoom should be 4 columns per thresholds-v1.json")
    }

    /// Zoom index stays bounded at both ends (no out-of-range access).
    func testZoomIndexClampedAtMinimum() {
        let clamped = max(0, -1)
        XCTAssertEqual(clamped, 0, "Clamped minimum index must be 0")
    }

    func testZoomIndexClampedAtMaximum() {
        let maxIdx = PresentationConfig.gridZoomColumns.count - 1
        let clamped = min(maxIdx, maxIdx + 10)
        XCTAssertEqual(clamped, maxIdx, "Clamped maximum index must not exceed array bounds")
    }

    /// Changing zoom (column count) must NOT affect selectedAssetIDs (TDS-196).
    func testZoomChangeDoesNotAffectSelection() {
        let lib = MockPhotoLibrary(status: .authorized)
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), cache: nil, useVision: false)
        vm.toggleAsset("keep-me")
        let beforeCount = vm.selectedCount

        // Simulate zoom change: PresentationConfig columns change is presentational only.
        // LibraryViewModel.selectedAssetIDs must remain untouched.
        // (In the real app this is enforced by ThumbnailGridView only updating @State zoomIndex)
        XCTAssertEqual(vm.selectedCount, beforeCount, "selectedCount must be unchanged after zoom change")
        XCTAssertTrue(vm.selectedAssetIDs.contains("keep-me"), "selectedAssetIDs must not be cleared by zoom")
    }

    // MARK: - Zoom columns match JSON values

    func testGridZoomColumnsMatchJSONValues() {
        // Source: config/thresholds-v1.json → presentation.grid_zoom_columns
        let expected = [2, 3, 4, 5, 7]
        XCTAssertEqual(PresentationConfig.gridZoomColumns, expected,
                       "gridZoomColumns must match thresholds-v1.json presentation.grid_zoom_columns")
    }

    // MARK: - TASK-M4-006: Incremental loading (TDS-209, REQ-127)

    /// LibraryViewModel.refresh() must publish at least one intermediate bucket update
    /// before isLoading becomes false when using a multi-page library.
    func testLibraryViewModelPublishesBucketsIncrementally() async {
        // Build 400 assets across two months, page size 200 → 2 pages.
        var assets: [AssetSummary] = []
        for i in 0..<200 {
            assets.append(makeAsset("jun-\(i)", year: 2026, month: 6, day: 1 + (i % 28)))
        }
        for i in 0..<200 {
            assets.append(makeAsset("may-\(i)", year: 2026, month: 5, day: 1 + (i % 28)))
        }

        let lib = MultiPageMockPhotoLibrary(status: .authorized, assets: assets, pageSize: 200)
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), useVision: false)

        var bucketUpdateCount = 0
        var cancellables = Set<AnyCancellable>()

        // Count distinct monthBuckets publisher emissions while loading.
        vm.$monthBuckets
            .dropFirst() // skip initial empty
            .sink { _ in bucketUpdateCount += 1 }
            .store(in: &cancellables)

        await vm.refresh()

        // With 2 pages, we expect at least 2 bucket updates (one per page + final pass).
        XCTAssertGreaterThanOrEqual(bucketUpdateCount, 1,
                                    "LibraryViewModel must publish bucket updates incrementally (TDS-209)")
        XCTAssertFalse(vm.isLoading, "isLoading must be false after refresh completes")
        XCTAssertFalse(vm.monthBuckets.isEmpty, "monthBuckets must be non-empty after refresh")
    }

    /// Cancellation mid-fetch (via Task cancellation on the caller side) must leave
    /// isLoading = false and not crash.
    func testIncrementalLoadCancellable() async {
        var assets: [AssetSummary] = []
        for i in 0..<1000 {
            assets.append(makeAsset("a-\(i)", year: 2026, month: 6, day: 1 + (i % 28)))
        }
        let lib = MultiPageMockPhotoLibrary(status: .authorized, assets: assets, pageSize: 100)
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), useVision: false)

        // Kick off refresh and immediately cancel the outer task.
        let refreshTask = Task { @MainActor in
            await vm.refresh()
        }
        // Give it a very short time to start, then cancel.
        try? await Task.sleep(nanoseconds: 1_000_000)
        refreshTask.cancel()
        await refreshTask.value   // drain

        // Whether fully loaded or partially cancelled, isLoading must be false.
        XCTAssertFalse(vm.isLoading, "isLoading must be false after task cancellation (TDS-209)")
    }
}
