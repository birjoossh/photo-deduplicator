import Foundation
import Photos
import UIKit
import CoreGraphics
import DedupEngine

/// Concrete PhotoKit-backed implementation of `PhotoLibraryServicing`.
///
/// PhotoKit types are not `Sendable`; access is funneled through this class and
/// PhotoKit's own thread-safe managers, so it is `@unchecked Sendable`.
final class PhotoKitLibraryService: NSObject, PhotoLibraryServicing, @unchecked Sendable {
    private let imageManager = PHCachingImageManager()
    private var changeHandler: (@Sendable () -> Void)?

    var authorizationStatus: PhotoAuthStatus {
        Self.map(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    func requestAuthorization() async -> PhotoAuthStatus {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return Self.map(status)
    }

    private static func map(_ status: PHAuthorizationStatus) -> PhotoAuthStatus {
        switch status {
        case .notDetermined: return .notDetermined
        case .restricted: return .restricted
        case .denied: return .denied
        case .limited: return .limited
        case .authorized: return .authorized
        @unknown default: return .denied
        }
    }

    // MARK: - Fetch

    func fetchAssets() async -> [AssetSummary] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(
            format: "mediaType == %d || mediaType == %d",
            PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue
        )
        let result = PHAsset.fetchAssets(with: options)
        return summaries(from: result)
    }

    func fetchAssets(withIdentifiers ids: [String]) async -> [AssetSummary] {
        guard !ids.isEmpty else { return [] }
        let result = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        return summaries(from: result)
    }

    func fetchAssetsIncrementally(pageSize: Int, onPage: @escaping @Sendable ([AssetSummary]) -> Void) async {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(
            format: "mediaType == %d || mediaType == %d",
            PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue
        )
        let result = PHAsset.fetchAssets(with: options)
        let total = result.count
        guard total > 0 else { return }

        // Enumerate in pageSize chunks, calling onPage after each page.
        // This yields control back to callers (e.g. LibraryViewModel) after each page
        // so the UI can update incrementally (TDS-209, REQ-127).
        //
        // TASK-M5-003: `await Task.yield()` at the top of each iteration allows the
        // cooperative scheduler to service UI run-loop events between pages, ensuring
        // the main thread is not monopolized for large libraries (TDS-213, TDS-111).
        // DEBUG-only assertion guards against future regressions that move this call to main.
        var offset = 0
        while offset < total {
            // Yield to cooperative scheduler before processing each page (TDS-213, TDS-111).
            await Task.yield()
            // Guard against task cancellation between pages (TDS-194).
            guard !Task.isCancelled else { return }
            assert(!Thread.isMainThread, "fetchAssetsIncrementally must not run on the main thread (TDS-213)")
            let end = min(offset + pageSize, total)
            var page: [AssetSummary] = []
            page.reserveCapacity(end - offset)
            result.enumerateObjects(at: IndexSet(integersIn: offset..<end), options: []) { asset, _, _ in
                guard asset.mediaType == .image || asset.mediaType == .video else { return }
                page.append(Self.summary(for: asset))
            }
            if !page.isEmpty { onPage(page) }
            offset = end
        }
    }

    private func summaries(from result: PHFetchResult<PHAsset>) -> [AssetSummary] {
        var out: [AssetSummary] = []
        out.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            guard asset.mediaType == .image || asset.mediaType == .video else { return }
            out.append(Self.summary(for: asset))
        }
        return out
    }

    private static func summary(for asset: PHAsset) -> AssetSummary {
        let kind: AssetSummary.MediaKind = asset.mediaType == .video ? .video : .image
        return AssetSummary(
            id: asset.localIdentifier,
            mediaKind: kind,
            creationDate: asset.creationDate ?? .distantPast,
            modificationDate: asset.modificationDate ?? asset.creationDate ?? .distantPast,
            pixelWidth: asset.pixelWidth,
            pixelHeight: asset.pixelHeight,
            byteSize: estimatedBytes(for: asset, kind: kind),
            isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot),
            burstID: asset.burstIdentifier
        )
    }

    /// Real resource size for videos (needed for the large-video junk rule);
    /// a fast heuristic for images to avoid iterating resources for the whole
    /// library. Reclaimable totals only need to be a good estimate.
    private static func estimatedBytes(for asset: PHAsset, kind: AssetSummary.MediaKind) -> Int64 {
        switch kind {
        case .video:
            let resources = PHAssetResource.assetResources(for: asset)
            let size = resources.reduce(Int64(0)) { acc, res in
                acc + ((res.value(forKey: "fileSize") as? Int64) ?? 0)
            }
            return size
        case .image:
            // ~0.3 bytes/pixel approximates a typical JPEG/HEIC.
            return Int64(Double(asset.pixelWidth * asset.pixelHeight) * 0.30)
        }
    }

    // MARK: - Image loading

    func loadGrayscaleThumbnail(for id: String, maxDimension: Int) async -> GrayscaleImage? {
        guard let cg = await requestCGImage(id: id, maxDimension: maxDimension) else { return nil }
        return ImageDecoder.grayscale(from: cg, maxDimension: maxDimension)
    }

    func loadDisplayThumbnail(for id: String, maxDimension: Int) async -> CGImage? {
        await requestCGImage(id: id, maxDimension: maxDimension)
    }

    private func requestCGImage(id: String, maxDimension: Int) async -> CGImage? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject
        else { return nil }

        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = false        // no forced iCloud download
        options.deliveryMode = .highQualityFormat     // single callback
        options.resizeMode = .fast
        options.isSynchronous = false

        let target = CGSize(width: maxDimension, height: maxDimension)
        let manager = imageManager
        return await withCheckedContinuation { (continuation: CheckedContinuation<CGImage?, Never>) in
            manager.requestImage(
                for: asset, targetSize: target, contentMode: .aspectFit, options: options
            ) { image, info in
                if let degraded = info?[PHImageResultIsDegradedKey] as? Bool, degraded { return }
                continuation.resume(returning: image?.cgImage)
            }
        }
    }

    // MARK: - Delete (single batched change → one OS prompt)

    func deleteAssets(withIdentifiers ids: [String]) async throws -> DeleteOutcome {
        guard !ids.isEmpty else { return .completed }
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        guard assets.count > 0 else { return .completed }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assets)
            }
            return .completed
        } catch let error as NSError {
            // User dismissing the system confirmation surfaces as cancelled.
            if error.domain == PHPhotosErrorDomain,
               error.code == PHPhotosError.userCancelled.rawValue {
                return .cancelled
            }
            throw error
        }
    }

    // MARK: - Change observation

    func observeChanges(_ onChange: @escaping @Sendable () -> Void) {
        changeHandler = onChange
        PHPhotoLibrary.shared().register(self)
    }
}

extension PhotoKitLibraryService: PHPhotoLibraryChangeObserver {
    func photoLibraryDidChange(_ changeInstance: PHChange) {
        changeHandler?()
    }
}
