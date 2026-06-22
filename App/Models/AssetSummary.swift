import Foundation

/// Lightweight, PhotoKit-free description of a single library asset. The
/// `PhotoLibraryService` builds these from `PHAsset`s; the engine and view models
/// operate on them so they stay unit-testable without a real photo library.
struct AssetSummary: Identifiable, Sendable, Equatable {
    enum MediaKind: Sendable, Equatable { case image, video }

    let id: String                 // PHAsset.localIdentifier
    let mediaKind: MediaKind
    let creationDate: Date
    let modificationDate: Date
    let pixelWidth: Int
    let pixelHeight: Int
    /// Byte size of the underlying resource (best-effort; 0 if unknown).
    let byteSize: Int64
    let isScreenshot: Bool
    let burstID: String?

    var pixelCount: Int { pixelWidth * pixelHeight }

    init(
        id: String,
        mediaKind: MediaKind,
        creationDate: Date,
        modificationDate: Date,
        pixelWidth: Int,
        pixelHeight: Int,
        byteSize: Int64,
        isScreenshot: Bool = false,
        burstID: String? = nil
    ) {
        self.id = id
        self.mediaKind = mediaKind
        self.creationDate = creationDate
        self.modificationDate = modificationDate
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.byteSize = byteSize
        self.isScreenshot = isScreenshot
        self.burstID = burstID
    }
}
