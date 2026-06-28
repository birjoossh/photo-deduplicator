import Foundation
import SwiftData

/// SwiftData model for persisting `AssetSummary` metadata across app launches.
/// Used by `BucketMetadataCache` to hydrate the bucket browser before PhotoKit
/// fetch completes (REQ-130, TDS-212, TDS-059–TDS-063).
///
/// IMPORTANT: This model is registered ONLY in `BucketMetadataCache`'s ModelContainer
/// ("ReclaimBrowserMetadata"). It must NEVER be added to the AnalysisCache container
/// ("ReclaimAnalysis") — the two stores must remain separate (TDS-110).
@Model
final class CachedAssetSummary {
    /// PHAsset.localIdentifier — the stable, unique key for this row.
    @Attribute(.unique) var localIdentifier: String

    /// Raw string form of `AssetSummary.MediaKind` ("image" or "video").
    var mediaKindRaw: String

    var creationDate: Date
    var modificationDate: Date
    var pixelWidth: Int
    var pixelHeight: Int
    var byteSize: Int64
    var isScreenshot: Bool
    var burstID: String?

    init(from summary: AssetSummary) {
        self.localIdentifier = summary.id
        self.mediaKindRaw = summary.mediaKind == .video ? "video" : "image"
        self.creationDate = summary.creationDate
        self.modificationDate = summary.modificationDate
        self.pixelWidth = summary.pixelWidth
        self.pixelHeight = summary.pixelHeight
        self.byteSize = summary.byteSize
        self.isScreenshot = summary.isScreenshot
        self.burstID = summary.burstID
    }

    /// Converts back to an `AssetSummary` for use in view models.
    func toAssetSummary() -> AssetSummary {
        AssetSummary(
            id: localIdentifier,
            mediaKind: mediaKindRaw == "video" ? .video : .image,
            creationDate: creationDate,
            modificationDate: modificationDate,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            byteSize: byteSize,
            isScreenshot: isScreenshot,
            burstID: burstID
        )
    }

    /// Returns true when this cached row is still fresh for the given live asset.
    /// Freshness is determined by `modificationDate` equality — matches the pattern
    /// used by `AssetAnalysis.isFresh(for:)` (TDS-212).
    func isFresh(for summary: AssetSummary) -> Bool {
        modificationDate == summary.modificationDate
    }
}
