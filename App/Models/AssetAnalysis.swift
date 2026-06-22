import Foundation
import SwiftData

/// Persisted per-asset analysis result (issue 05). Keyed by `PHAsset.localIdentifier`
/// so re-scans can reuse work for unchanged assets and only re-analyze
/// new/changed ones. Stored in a local SwiftData container — never leaves device.
@Model
final class AssetAnalysis {
    /// PHAsset.localIdentifier — unique key.
    @Attribute(.unique) var localIdentifier: String
    /// dHash bits (UInt64 stored as Int bit-pattern; SwiftData has no UInt64).
    var dHashBitPattern: Int
    /// Vision feature print payload (issue 07), cached for reuse. nil until computed.
    var featurePrintData: Data?
    var qualityScore: Double
    /// Bitmask of junk flags (see `JunkFlags`).
    var junkFlags: Int
    /// Used to detect edits: a changed modificationDate invalidates the row.
    var modificationDate: Date
    /// When this analysis row was computed.
    var analyzedAt: Date

    init(
        localIdentifier: String,
        dHash: UInt64,
        featurePrintData: Data? = nil,
        qualityScore: Double,
        junkFlags: Int = 0,
        modificationDate: Date,
        analyzedAt: Date = .now
    ) {
        self.localIdentifier = localIdentifier
        self.dHashBitPattern = Int(bitPattern: UInt(dHash))
        self.featurePrintData = featurePrintData
        self.qualityScore = qualityScore
        self.junkFlags = junkFlags
        self.modificationDate = modificationDate
        self.analyzedAt = analyzedAt
    }

    var dHash: UInt64 { UInt64(UInt(bitPattern: dHashBitPattern)) }

    /// True when this cached row is still valid for the given asset state.
    func isFresh(for asset: AssetSummary) -> Bool {
        modificationDate == asset.modificationDate
    }
}

enum JunkFlags {
    static let screenshot = 1 << 0
    static let largeVideo = 1 << 1
}
