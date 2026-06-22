import XCTest
@testable import Reclaim

final class BucketingTests: XCTestCase {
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

    func testMonthBucketsGroupAndCount() {
        let assets = [
            Fixtures.asset("a"), Fixtures.asset("b"), Fixtures.asset("c")
        ].enumerated().map { i, a in
            AssetSummary(id: a.id, mediaKind: .image,
                         creationDate: [date(2026, 6, 1), date(2026, 6, 15), date(2026, 5, 2)][i],
                         modificationDate: date(2026, 6, 1),
                         pixelWidth: 100, pixelHeight: 100, byteSize: 1000)
        }
        let buckets = Bucketing.monthBuckets(from: assets, calendar: utc)
        XCTAssertEqual(buckets.count, 2)
        XCTAssertEqual(buckets.first?.id, "2026-06")          // newest first
        XCTAssertEqual(buckets.first?.assetCount, 2)
        XCTAssertEqual(buckets.last?.id, "2026-05")
        XCTAssertEqual(buckets.last?.assetCount, 1)
    }

    func testYearBucketsRollUpAndSumBytes() {
        let assets = [
            AssetSummary(id: "a", mediaKind: .image, creationDate: date(2025, 1, 1),
                         modificationDate: date(2025, 1, 1), pixelWidth: 10, pixelHeight: 10, byteSize: 500),
            AssetSummary(id: "b", mediaKind: .image, creationDate: date(2026, 3, 1),
                         modificationDate: date(2026, 3, 1), pixelWidth: 10, pixelHeight: 10, byteSize: 700),
            AssetSummary(id: "c", mediaKind: .image, creationDate: date(2026, 9, 1),
                         modificationDate: date(2026, 9, 1), pixelWidth: 10, pixelHeight: 10, byteSize: 300)
        ]
        let years = Bucketing.yearBuckets(from: assets, calendar: utc)
        XCTAssertEqual(years.map(\.id), ["2026", "2025"])
        XCTAssertEqual(years.first?.assetCount, 2)
        XCTAssertEqual(years.first?.totalBytes, 1000)
        XCTAssertEqual(years.last?.totalBytes, 500)
    }

    func testEmptyLibraryProducesNoBuckets() {
        XCTAssertTrue(Bucketing.monthBuckets(from: [], calendar: utc).isEmpty)
        XCTAssertTrue(Bucketing.yearBuckets(from: [], calendar: utc).isEmpty)
    }
}
