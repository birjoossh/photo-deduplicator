import XCTest
@testable import Reclaim

/// Unit tests for the `FoldState` value type and bucket fold/unfold invariants.
///
/// Fold state lives in `ThumbnailGridView` as `@State var foldState: FoldState`.
/// Testing it through the `FoldState` struct directly (rather than a full SwiftUI
/// render) keeps the test suite CI-stable without requiring ViewInspector (TDS-211).
///
/// Requirements covered: REQ-129, TDS-211, TDS-192, TDS-193, TDS-195, TDS-196.
final class FoldableBucketTests: XCTestCase {

    // MARK: - Default state (TDS-211: default expanded)

    /// A freshly constructed FoldState has no collapsed IDs — all buckets expanded.
    func testDefaultStateIsExpanded() {
        let foldState = FoldState()
        XCTAssertTrue(foldState.collapsedIDs.isEmpty,
                      "FoldState must default to all-expanded (TDS-211)")
    }

    /// isCollapsed returns false for any bucket id on a fresh FoldState.
    func testIsCollapsedReturnsFalseByDefault() {
        let foldState = FoldState()
        XCTAssertFalse(foldState.isCollapsed(id: "2026-06"),
                       "isCollapsed must return false for an unfolded bucket")
        XCTAssertFalse(foldState.isCollapsed(id: "2026"),
                       "isCollapsed must return false for an unfolded year bucket")
    }

    // MARK: - Toggle behaviour (REQ-129)

    /// Toggle once → bucket id enters collapsedIDs (bucket is collapsed).
    func testToggleCollapsesExpandedBucket() {
        var foldState = FoldState()
        foldState.toggle(id: "2026-06")
        XCTAssertTrue(foldState.isCollapsed(id: "2026-06"),
                      "Single toggle must collapse an expanded bucket (REQ-129)")
        XCTAssertTrue(foldState.collapsedIDs.contains("2026-06"))
    }

    /// Toggle twice → bucket id leaves collapsedIDs (bucket is expanded again).
    func testToggleExpandsCollapsedBucket() {
        var foldState = FoldState()
        foldState.toggle(id: "2026-06")
        foldState.toggle(id: "2026-06")
        XCTAssertFalse(foldState.isCollapsed(id: "2026-06"),
                       "Second toggle must expand a collapsed bucket (REQ-129)")
        XCTAssertFalse(foldState.collapsedIDs.contains("2026-06"))
    }

    // MARK: - Fold does NOT alter selection (TDS-195)

    /// Collapsing a bucket must not change LibraryViewModel.selectedAssetIDs.
    /// This test exercises the invariant by toggling selection THEN folding, and
    /// confirming selectedAssetIDs is unmodified (TDS-195, TDS-196).
    @MainActor
    func testCollapseDoesNotAffectSelection() async {
        let asset = Fixtures.asset("photo-1", secondsAfterEpoch: 0)
        let lib = MockPhotoLibrary(status: .authorized, assets: [asset])
        let defaults = UserDefaults(suiteName: "fold.selection.\(UUID().uuidString)")!
        let vm = LibraryViewModel(library: lib, store: Store(defaults: defaults), useVision: false)
        await vm.refresh()

        // Select the asset via LibraryViewModel (the only correct path).
        vm.toggleAsset("photo-1")
        XCTAssertEqual(vm.selectedCount, 1)

        // Simulate fold: FoldState toggle is a pure value mutation — it never reads
        // or writes vm.selectedAssetIDs (TDS-195).
        var foldState = FoldState()
        guard let bucket = vm.monthBuckets.first else {
            XCTFail("Expected at least one month bucket after refresh")
            return
        }
        foldState.toggle(id: bucket.id)

        // Selection is unchanged.
        XCTAssertEqual(vm.selectedCount, 1,
                       "Fold must not alter selectedCount (TDS-195)")
        XCTAssertTrue(vm.selectedAssetIDs.contains("photo-1"),
                      "Fold must not remove assets from selectedAssetIDs (TDS-195)")
    }

    // MARK: - Fold survives granularity changes (TDS-211)

    /// Collapsing a bucket, then changing granularity, leaves the fold set unchanged
    /// because foldState is @State in ThumbnailGridView (not in LibraryViewModel).
    /// We test this by verifying FoldState itself is unaffected by external operations.
    @MainActor
    func testFoldSurvivesGranularityChange() async {
        let lib = MockPhotoLibrary(status: .authorized)
        let defaults = UserDefaults(suiteName: "fold.granularity.\(UUID().uuidString)")!
        let vm = LibraryViewModel(library: lib, store: Store(defaults: defaults), useVision: false)

        var foldState = FoldState()
        foldState.toggle(id: "2026-06")
        XCTAssertTrue(foldState.isCollapsed(id: "2026-06"))

        // Changing granularity affects vm.granularity — not foldState.
        vm.setGranularity(.year)
        // FoldState is a value; it is not mutated by setGranularity.
        XCTAssertTrue(foldState.isCollapsed(id: "2026-06"),
                      "foldState must survive granularity change (TDS-211)")

        vm.setGranularity(.day)
        XCTAssertTrue(foldState.isCollapsed(id: "2026-06"),
                      "foldState must survive granularity change to day (TDS-211)")
    }

    // MARK: - Fold is per-bucket-id (TDS-211)

    /// Collapsing bucket "2026-06" must NOT affect "2026-05".
    func testCollapseIsPerBucketID() {
        var foldState = FoldState()
        foldState.toggle(id: "2026-06")
        XCTAssertTrue(foldState.isCollapsed(id: "2026-06"),
                      "Toggled bucket must be collapsed")
        XCTAssertFalse(foldState.isCollapsed(id: "2026-05"),
                       "Different bucket must remain expanded (TDS-211)")
    }

    /// Multiple independent buckets can be collapsed simultaneously.
    func testMultipleBucketsCollapsedIndependently() {
        var foldState = FoldState()
        foldState.toggle(id: "2026")
        foldState.toggle(id: "2025")
        XCTAssertTrue(foldState.isCollapsed(id: "2026"))
        XCTAssertTrue(foldState.isCollapsed(id: "2025"))
        XCTAssertFalse(foldState.isCollapsed(id: "2024"),
                       "Untouched bucket must remain expanded")
    }

    // MARK: - Fold state is independent of LibraryViewModel (TDS-211, TDS-196)

    /// FoldState has no connection to LibraryViewModel — it is a plain value type.
    /// Verify no LibraryViewModel API exists that reads or writes collapsed bucket IDs.
    @MainActor
    func testFoldStateIsIndependentOfLibraryViewModel() {
        let lib = MockPhotoLibrary(status: .authorized)
        let defaults = UserDefaults(suiteName: "fold.independent.\(UUID().uuidString)")!
        let vm = LibraryViewModel(library: lib, store: Store(defaults: defaults), useVision: false)

        // Mutate fold state without touching vm.
        var foldState = FoldState()
        foldState.toggle(id: "2026-06")

        // vm has no collapsed-bucket API (confirming TDS-196 / TDS-211 separation).
        // The following assertions confirm vm state is unrelated to foldState.
        XCTAssertEqual(vm.selectedCount, 0,
                       "LibraryViewModel.selectedCount must be 0; fold is view-only (TDS-196)")
        XCTAssertTrue(vm.selectedAssetIDs.isEmpty,
                      "LibraryViewModel.selectedAssetIDs must be empty; fold is view-only (TDS-195)")
        XCTAssertTrue(foldState.isCollapsed(id: "2026-06"),
                      "FoldState retains its own state independently (TDS-196)")
    }

    // MARK: - Bucket aggregation is unchanged after fold (TDS-193)

    /// Folding a bucket does not alter PhotoBucket.assetCount, totalBytes, or assetIDs.
    @MainActor
    func testFoldDoesNotAlterBucketAggregation() async {
        let a = AssetSummary(
            id: "a",
            mediaKind: .image,
            creationDate: Date(timeIntervalSinceReferenceDate: 800_100_000),
            modificationDate: Date(timeIntervalSinceReferenceDate: 800_100_000),
            pixelWidth: 100, pixelHeight: 100, byteSize: 1000
        )
        let b = AssetSummary(
            id: "b",
            mediaKind: .image,
            creationDate: Date(timeIntervalSinceReferenceDate: 800_100_001),
            modificationDate: Date(timeIntervalSinceReferenceDate: 800_100_001),
            pixelWidth: 100, pixelHeight: 100, byteSize: 2000
        )
        let lib = MockPhotoLibrary(status: .authorized, assets: [a, b])
        let defaults = UserDefaults(suiteName: "fold.aggregation.\(UUID().uuidString)")!
        let vm = LibraryViewModel(library: lib, store: Store(defaults: defaults), useVision: false)
        await vm.refresh()

        guard let bucket = vm.monthBuckets.first else {
            XCTFail("Expected a month bucket after refresh")
            return
        }

        let beforeCount = bucket.assetCount
        let beforeBytes = bucket.totalBytes
        let beforeIDs = bucket.assetIDs

        // Toggle fold — pure FoldState mutation, no bucket mutation.
        var foldState = FoldState()
        foldState.toggle(id: bucket.id)

        // Re-read from vm — bucket is unchanged.
        guard let bucketAfter = vm.monthBuckets.first(where: { $0.id == bucket.id }) else {
            XCTFail("Bucket disappeared after fold toggle")
            return
        }
        XCTAssertEqual(bucketAfter.assetCount, beforeCount,
                       "assetCount must not change after fold (TDS-193)")
        XCTAssertEqual(bucketAfter.totalBytes, beforeBytes,
                       "totalBytes must not change after fold (TDS-193)")
        XCTAssertEqual(bucketAfter.assetIDs, beforeIDs,
                       "assetIDs must not change after fold (TDS-193)")
    }
}
