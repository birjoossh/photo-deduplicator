import XCTest
@testable import Reclaim
import DedupEngine

/// Tests for per-bucket scan-status and reclaimable-bytes tracking (TASK-M4-002).
/// Verifies REQ-047, TDS-204.
@MainActor
final class BucketScanStatusTests: XCTestCase {

    // MARK: - Helpers

    private func freshDefaults() -> UserDefaults {
        UserDefaults(suiteName: "test.bucketstatus.\(UUID().uuidString)")!
    }

    private func makeAsset(_ id: String, year: Int = 2026, month: Int = 6, day: Int = 15,
                            bytes: Int64 = 1_000_000) -> AssetSummary {
        var comps = DateComponents()
        comps.year = year; comps.month = month; comps.day = day
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let date = cal.date(from: comps)!
        return AssetSummary(
            id: id, mediaKind: .image,
            creationDate: date, modificationDate: date,
            pixelWidth: 1000, pixelHeight: 1000, byteSize: bytes
        )
    }

    // MARK: - Fresh buckets default to .notScanned

    func testBucketDefaultsToNotScanned() {
        let a = makeAsset("a")
        let b = makeAsset("b")
        let buckets = Bucketing.monthBuckets(from: [a, b])
        for bucket in buckets {
            XCTAssertEqual(bucket.scanStatus, .notScanned,
                           "Fresh bucket must have scanStatus == .notScanned (TDS-204)")
            XCTAssertNil(bucket.reclaimableBytes,
                         "Fresh bucket must have reclaimableBytes == nil (TDS-204)")
        }
    }

    // MARK: - LibraryViewModel.updateBucketStatus updates the bucket

    func testBucketTransitionsToScanningOnStart() async {
        let a = makeAsset("a")
        let lib = MockPhotoLibrary(status: .authorized, assets: [a])
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), useVision: false)
        await vm.refresh()

        guard let bucket = vm.monthBuckets.first(where: { $0.id == "2026-06" }) else {
            XCTFail("Expected June 2026 bucket")
            return
        }
        XCTAssertEqual(bucket.scanStatus, .notScanned, "Pre-scan status must be .notScanned")

        vm.updateBucketStatus(id: "2026-06", status: .scanning, reclaimable: nil)

        let updated = vm.monthBuckets.first(where: { $0.id == "2026-06" })
        XCTAssertEqual(updated?.scanStatus, .scanning,
                       "Bucket must transition to .scanning when scan starts (TDS-204)")
        XCTAssertNil(updated?.reclaimableBytes,
                     "reclaimableBytes must remain nil while scanning")
    }

    // MARK: - After scan, .scanned with reclaimable set

    func testBucketTransitionsToScannedWithReclaimable() async {
        let a = makeAsset("a", bytes: 2_000_000)
        let lib = MockPhotoLibrary(status: .authorized, assets: [a])
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), useVision: false)
        await vm.refresh()

        vm.updateBucketStatus(id: "2026-06", status: .scanned, reclaimable: 1_500_000)

        let updated = vm.monthBuckets.first(where: { $0.id == "2026-06" })
        XCTAssertEqual(updated?.scanStatus, .scanned,
                       "Bucket must be .scanned after scan completes (TDS-204)")
        XCTAssertEqual(updated?.reclaimableBytes, 1_500_000,
                       "reclaimableBytes must reflect the sum of preCheckedBytes from scan groups")
    }

    // MARK: - Reclaimable is distinct from totalBytes

    func testReclaimableDistinctFromTotalBytes() async {
        let a = makeAsset("a", bytes: 5_000_000)
        let b = makeAsset("b", bytes: 3_000_000)
        let lib = MockPhotoLibrary(status: .authorized, assets: [a, b])
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), useVision: false)
        await vm.refresh()

        guard let bucket = vm.monthBuckets.first(where: { $0.id == "2026-06" }) else {
            XCTFail("Expected June 2026 bucket")
            return
        }

        // Total bytes is the sum of all assets.
        XCTAssertEqual(bucket.totalBytes, 8_000_000, "totalBytes must equal sum of all asset sizes")
        // Before scan, reclaimable is nil.
        XCTAssertNil(bucket.reclaimableBytes,
                     "reclaimableBytes must be nil before the bucket is scanned (TDS-204)")

        // Simulate a scan that found 2 MB reclaimable (less than total).
        vm.updateBucketStatus(id: "2026-06", status: .scanned, reclaimable: 2_000_000)

        let updated = vm.monthBuckets.first(where: { $0.id == "2026-06" })
        let reclaimable = updated?.reclaimableBytes ?? 0
        XCTAssertLessThanOrEqual(reclaimable, updated?.totalBytes ?? 0,
                                 "reclaimable must be <= totalBytes")
        XCTAssertNotEqual(reclaimable, updated?.totalBytes ?? 0,
                          "reclaimable (pre-check subset) should be distinct from totalBytes")
    }
}
