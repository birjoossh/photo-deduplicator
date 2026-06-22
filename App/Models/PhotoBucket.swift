import Foundation

/// Per-bucket scan lifecycle state (TDS-204, REQ-047).
/// Fresh buckets default to `.notScanned`; status is updated by `LibraryViewModel`
/// as scans start and complete for each bucket.
enum BucketScanStatus: Sendable, Equatable {
    case notScanned
    case scanning
    case scanned
}

/// A Year, Month, Week, or Day time bucket shown in the browser.
struct PhotoBucket: Identifiable, Sendable, Equatable {
    enum Granularity: String, CaseIterable, Sendable, Equatable {
        case day, week, month, year
    }

    let id: String          // stable key, e.g. "2026", "2026-06", "2026-W23", "2026-06-21"
    let granularity: Granularity
    let title: String       // "2026", "June 2026", "Week 23, 2026", "June 21, 2026"
    let year: Int
    let month: Int?         // nil for year buckets
    let week: Int?          // ISO week number, set for .week granularity
    let day: Int?           // day of month, set for .day granularity
    let assetCount: Int
    /// Sum of resource byte sizes of assets in the bucket (estimate of total).
    let totalBytes: Int64
    /// Local identifiers of the assets in this bucket, newest first.
    let assetIDs: [String]
    /// Scan lifecycle status for this bucket (TDS-204, REQ-047).
    let scanStatus: BucketScanStatus
    /// Estimated bytes that would be freed by accepting the scan's pre-checked removals.
    /// Nil until the bucket has been scanned. Distinct from `totalBytes` (TDS-204).
    let reclaimableBytes: Int64?

    // Convenience init preserving backward compatibility (year/month buckets)
    init(
        id: String,
        granularity: Granularity,
        title: String,
        year: Int,
        month: Int?,
        assetCount: Int,
        totalBytes: Int64,
        assetIDs: [String],
        week: Int? = nil,
        day: Int? = nil,
        scanStatus: BucketScanStatus = .notScanned,
        reclaimableBytes: Int64? = nil
    ) {
        self.id = id
        self.granularity = granularity
        self.title = title
        self.year = year
        self.month = month
        self.week = week
        self.day = day
        self.assetCount = assetCount
        self.totalBytes = totalBytes
        self.assetIDs = assetIDs
        self.scanStatus = scanStatus
        self.reclaimableBytes = reclaimableBytes
    }

    /// Returns a copy of this bucket with updated scan status and reclaimable bytes.
    func withScanStatus(_ status: BucketScanStatus, reclaimableBytes: Int64? = nil) -> PhotoBucket {
        PhotoBucket(
            id: id, granularity: granularity, title: title,
            year: year, month: month,
            assetCount: assetCount, totalBytes: totalBytes, assetIDs: assetIDs,
            week: week, day: day,
            scanStatus: status,
            reclaimableBytes: reclaimableBytes ?? self.reclaimableBytes
        )
    }
}

/// Pure bucketing logic — no PhotoKit — so it is fully unit-testable.
enum Bucketing {
    /// Groups assets into Month buckets (one per calendar month present),
    /// sorted newest first. Month granularity is the primary browser axis;
    /// `years` rolls these up.
    static func monthBuckets(from assets: [AssetSummary], calendar: Calendar = .current) -> [PhotoBucket] {
        var groups: [String: [AssetSummary]] = [:]
        for asset in assets {
            let comps = calendar.dateComponents([.year, .month], from: asset.creationDate)
            guard let y = comps.year, let m = comps.month else { continue }
            groups[String(format: "%04d-%02d", y, m), default: []].append(asset)
        }
        return groups.map { key, items in
            let comps = calendar.dateComponents([.year, .month], from: items[0].creationDate)
            let y = comps.year ?? 0
            let m = comps.month ?? 0
            return PhotoBucket(
                id: key,
                granularity: .month,
                title: monthTitle(year: y, month: m, calendar: calendar),
                year: y,
                month: m,
                assetCount: items.count,
                totalBytes: items.reduce(0) { $0 + $1.byteSize },
                assetIDs: items.sorted { $0.creationDate > $1.creationDate }.map(\.id)
            )
        }
        .sorted { ($0.year, $0.month ?? 0) > ($1.year, $1.month ?? 0) }
    }

    /// Rolls month buckets up into Year buckets, newest first.
    static func yearBuckets(from assets: [AssetSummary], calendar: Calendar = .current) -> [PhotoBucket] {
        var groups: [Int: [AssetSummary]] = [:]
        for asset in assets {
            let y = calendar.component(.year, from: asset.creationDate)
            groups[y, default: []].append(asset)
        }
        return groups.map { year, items in
            PhotoBucket(
                id: String(year),
                granularity: .year,
                title: String(year),
                year: year,
                month: nil,
                assetCount: items.count,
                totalBytes: items.reduce(0) { $0 + $1.byteSize },
                assetIDs: items.sorted { $0.creationDate > $1.creationDate }.map(\.id)
            )
        }
        .sorted { $0.year > $1.year }
    }

    /// Groups assets into Day buckets (one per calendar day present),
    /// sorted newest first. Empty buckets are excluded.
    static func dayBuckets(from assets: [AssetSummary], calendar: Calendar = .current) -> [PhotoBucket] {
        var groups: [String: [AssetSummary]] = [:]
        for asset in assets {
            let comps = calendar.dateComponents([.year, .month, .day], from: asset.creationDate)
            guard let y = comps.year, let m = comps.month, let d = comps.day else { continue }
            groups[String(format: "%04d-%02d-%02d", y, m, d), default: []].append(asset)
        }
        return groups.map { key, items in
            let comps = calendar.dateComponents([.year, .month, .day], from: items[0].creationDate)
            let y = comps.year ?? 0
            let m = comps.month ?? 0
            let d = comps.day ?? 0
            return PhotoBucket(
                id: key,
                granularity: .day,
                title: dayTitle(year: y, month: m, day: d, calendar: calendar),
                year: y,
                month: m,
                assetCount: items.count,
                totalBytes: items.reduce(0) { $0 + $1.byteSize },
                assetIDs: items.sorted { $0.creationDate > $1.creationDate }.map(\.id),
                week: nil,
                day: d
            )
        }
        .sorted { lhs, rhs in
            (lhs.year, lhs.month ?? 0, lhs.day ?? 0) > (rhs.year, rhs.month ?? 0, rhs.day ?? 0)
        }
    }

    /// Groups assets into ISO-week buckets (one per ISO 8601 week present),
    /// sorted newest first. Empty buckets are excluded.
    static func weekBuckets(from assets: [AssetSummary], calendar: Calendar = .current) -> [PhotoBucket] {
        // Build an ISO calendar for week computations
        var isoCal = calendar
        isoCal.firstWeekday = 2        // Monday
        isoCal.minimumDaysInFirstWeek = 4

        var groups: [String: [AssetSummary]] = [:]
        for asset in assets {
            let comps = isoCal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: asset.creationDate)
            guard let y = comps.yearForWeekOfYear, let w = comps.weekOfYear else { continue }
            groups[String(format: "%04d-W%02d", y, w), default: []].append(asset)
        }
        return groups.map { key, items in
            let comps = isoCal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: items[0].creationDate)
            let y = comps.yearForWeekOfYear ?? 0
            let w = comps.weekOfYear ?? 0
            return PhotoBucket(
                id: key,
                granularity: .week,
                title: weekTitle(year: y, week: w),
                year: y,
                month: nil,
                assetCount: items.count,
                totalBytes: items.reduce(0) { $0 + $1.byteSize },
                assetIDs: items.sorted { $0.creationDate > $1.creationDate }.map(\.id),
                week: w,
                day: nil
            )
        }
        .sorted { ($0.year, $0.week ?? 0) > ($1.year, $1.week ?? 0) }
    }

    private static func monthTitle(year: Int, month: Int, calendar: Calendar) -> String {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = 1
        let df = DateFormatter()
        df.calendar = calendar
        df.dateFormat = "LLLL yyyy"
        if let date = calendar.date(from: comps) { return df.string(from: date) }
        return "\(year)-\(month)"
    }

    private static func dayTitle(year: Int, month: Int, day: Int, calendar: Calendar) -> String {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        let df = DateFormatter()
        df.calendar = calendar
        df.dateFormat = "MMMM d, yyyy"
        if let date = calendar.date(from: comps) { return df.string(from: date) }
        return "\(year)-\(month)-\(day)"
    }

    private static func weekTitle(year: Int, week: Int) -> String {
        return "Week \(week), \(year)"
    }
}
