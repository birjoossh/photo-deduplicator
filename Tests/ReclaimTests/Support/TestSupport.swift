import Foundation
import CoreGraphics
@testable import Reclaim
import DedupEngine

// MARK: - Fixtures

enum Fixtures {
    static let epoch = Date(timeIntervalSinceReferenceDate: 800_000_000) // fixed for determinism

    static func asset(
        _ id: String,
        kind: AssetSummary.MediaKind = .image,
        secondsAfterEpoch: TimeInterval = 0,
        modified: TimeInterval = 0,
        width: Int = 4000,
        height: Int = 3000,
        bytes: Int64 = 3_000_000,
        screenshot: Bool = false,
        burst: String? = nil
    ) -> AssetSummary {
        AssetSummary(
            id: id,
            mediaKind: kind,
            creationDate: epoch.addingTimeInterval(secondsAfterEpoch),
            modificationDate: epoch.addingTimeInterval(modified),
            pixelWidth: width,
            pixelHeight: height,
            byteSize: bytes,
            isScreenshot: screenshot,
            burstID: burst
        )
    }

    /// A grayscale image with a left→right ramp (captured by dHash). `reversed`
    /// flips it to produce a maximally different dHash.
    static func gradient(reversed: Bool = false, size: Int = 32) -> GrayscaleImage {
        var px = [UInt8](repeating: 0, count: size * size)
        for y in 0..<size {
            for x in 0..<size {
                let v = UInt8((Double(reversed ? (size - 1 - x) : x) / Double(size - 1)) * 255)
                px[y * size + x] = v
            }
        }
        return GrayscaleImage(width: size, height: size, pixels: px)
    }

    /// Uniform flat image — low Laplacian variance (blurry/low quality).
    static func flat(_ value: UInt8 = 128, size: Int = 32) -> GrayscaleImage {
        GrayscaleImage(width: size, height: size, pixels: [UInt8](repeating: value, count: size * size))
    }

    /// High-frequency edges — high Laplacian variance (sharp/high quality).
    static func sharp(size: Int = 32) -> GrayscaleImage {
        var px = [UInt8](repeating: 0, count: size * size)
        for y in 0..<size {
            for x in 0..<size {
                px[y * size + x] = ((x / 2 + y / 2) % 2 == 0) ? 0 : 255
            }
        }
        return GrayscaleImage(width: size, height: size, pixels: px)
    }
}

// MARK: - Stubs

/// Serves pre-built grayscale images by id and counts how many were loaded
/// (used to verify incremental-rescan caching, issue 05).
final class StubThumbnailLoader: ThumbnailLoading, @unchecked Sendable {
    private let images: [String: GrayscaleImage]
    private let lock = NSLock()
    private(set) var loadCount = 0

    init(_ images: [String: GrayscaleImage]) { self.images = images }

    func grayscaleThumbnail(for id: String) async -> GrayscaleImage? {
        lock.withLock { loadCount += 1 }
        return images[id]
    }
}

/// Reports feature-print distance from a per-id "visual class": same class → 0,
/// different class → 1 (so the 0.35 threshold splits different classes).
struct StubFeaturePrinter: FeaturePrinting {
    let visualClass: [String: Int]
    func featureDistance(_ a: String, _ b: String) async -> Float? {
        guard let ca = visualClass[a], let cb = visualClass[b] else { return nil }
        return ca == cb ? 0.0 : 1.0
    }
}

/// Returns a fixed feature-print distance for every pair, regardless of asset IDs.
/// Used by `GroupTypeClassificationTests` to verify GroupType threshold branching (CF-001).
struct FixedDistanceFeaturePrinter: FeaturePrinting {
    let distance: Float
    func featureDistance(_ a: String, _ b: String) async -> Float? { distance }
}

/// Returns exact feature-print distances from a keyed map for precise threshold testing.
/// The key is formed by sorting the two asset IDs lexicographically and joining with ":".
/// Used by `GroupTypeClassificationTests` to exercise multi-subcluster splits (FINDING-001).
struct PairDistanceMapFeaturePrinter: FeaturePrinting {
    /// Map keyed by "\(minID):\(maxID)" → distance value in [0, 1].
    let distanceMap: [String: Float]

    func featureDistance(_ a: String, _ b: String) async -> Float? {
        let key = [a, b].sorted().joined(separator: ":")
        return distanceMap[key]
    }
}

/// In-memory `AnalysisCaching` for fast cache tests.
final class StubCache: AnalysisCaching, @unchecked Sendable {
    private var store: [String: CachedAnalysis] = [:]
    private let lock = NSLock()
    func cached(for ids: [String]) async -> [String: CachedAnalysis] {
        lock.withLock { store.filter { ids.contains($0.key) } }
    }
    func store(_ entries: [CachedAnalysis]) async {
        lock.withLock { for e in entries { store[e.id] = e } }
    }
}

/// Mock PhotoKit boundary for view-model tests.
final class MockPhotoLibrary: PhotoLibraryServicing, @unchecked Sendable {
    var status: PhotoAuthStatus
    var assets: [AssetSummary]
    var deleteOutcome: DeleteOutcome = .completed
    var deleteError: Error?
    private(set) var deletedIDs: [[String]] = []

    init(status: PhotoAuthStatus = .authorized, assets: [AssetSummary] = []) {
        self.status = status
        self.assets = assets
    }

    var authorizationStatus: PhotoAuthStatus { status }
    func requestAuthorization() async -> PhotoAuthStatus { status }
    func fetchAssets() async -> [AssetSummary] { assets }
    func fetchAssets(withIdentifiers ids: [String]) async -> [AssetSummary] {
        assets.filter { ids.contains($0.id) }
    }
    /// Single-batch implementation: calls `onPage` once with all assets.
    /// This preserves the existing test contract while satisfying the incremental protocol.
    /// Tests that need multi-page behaviour should set `pageSize` in `MultiPageMockPhotoLibrary`.
    func fetchAssetsIncrementally(pageSize: Int, onPage: @escaping @Sendable ([AssetSummary]) -> Void) async {
        if !assets.isEmpty { onPage(assets) }
    }
    func loadGrayscaleThumbnail(for id: String, maxDimension: Int) async -> GrayscaleImage? { nil }
    func loadDisplayThumbnail(for id: String, maxDimension: Int) async -> CGImage? { nil }
    func deleteAssets(withIdentifiers ids: [String]) async throws -> DeleteOutcome {
        if let deleteError { throw deleteError }
        deletedIDs.append(ids)
        return deleteOutcome
    }
    func observeChanges(_ onChange: @escaping @Sendable () -> Void) {}
}

/// In-memory stub for `BucketMetadataCaching`, used in tests (TASK-M5-002, TDS-212).
/// Thread-safe via NSLock; mirrors the `StubCache` pattern for `AnalysisCaching`.
final class StubBucketMetadataCache: BucketMetadataCaching, @unchecked Sendable {
    private var storeMap: [String: AssetSummary] = [:]
    private let lock = NSLock()

    /// Tracks how many times `store` was called (for assertion in cache-wiring tests).
    private(set) var storeCallCount = 0
    /// Tracks how many times `prune` was called.
    private(set) var pruneCallCount = 0

    func loadAll() async -> [AssetSummary] {
        lock.withLock { Array(storeMap.values) }
    }
    func store(_ summaries: [AssetSummary]) async {
        lock.withLock {
            for s in summaries { storeMap[s.id] = s }
            storeCallCount += 1
        }
    }
    func prune(keeping liveIDs: Set<String>) async {
        lock.withLock {
            storeMap = storeMap.filter { liveIDs.contains($0.key) }
            pruneCallCount += 1
        }
    }
    func update(_ summaries: [AssetSummary]) async {
        lock.withLock {
            for s in summaries {
                if storeMap[s.id] != nil { storeMap[s.id] = s }
            }
        }
    }
    func count() async -> Int {
        lock.withLock { storeMap.count }
    }
}

/// Multi-page mock that emits assets in pages of `pageSize`, used to test incremental loading.
final class MultiPageMockPhotoLibrary: PhotoLibraryServicing, @unchecked Sendable {
    var status: PhotoAuthStatus
    var assets: [AssetSummary]
    let pageSize: Int

    init(status: PhotoAuthStatus = .authorized, assets: [AssetSummary] = [], pageSize: Int = 200) {
        self.status = status
        self.assets = assets
        self.pageSize = pageSize
    }

    var authorizationStatus: PhotoAuthStatus { status }
    func requestAuthorization() async -> PhotoAuthStatus { status }
    func fetchAssets() async -> [AssetSummary] { assets }
    func fetchAssets(withIdentifiers ids: [String]) async -> [AssetSummary] {
        assets.filter { ids.contains($0.id) }
    }
    func fetchAssetsIncrementally(pageSize: Int, onPage: @escaping @Sendable ([AssetSummary]) -> Void) async {
        let ps = pageSize > 0 ? pageSize : self.pageSize
        var offset = 0
        while offset < assets.count {
            let end = min(offset + ps, assets.count)
            let page = Array(assets[offset..<end])
            onPage(page)
            offset = end
        }
    }
    func loadGrayscaleThumbnail(for id: String, maxDimension: Int) async -> GrayscaleImage? { nil }
    func loadDisplayThumbnail(for id: String, maxDimension: Int) async -> CGImage? { nil }
    func deleteAssets(withIdentifiers ids: [String]) async throws -> DeleteOutcome { .completed }
    func observeChanges(_ onChange: @escaping @Sendable () -> Void) {}
}
