import Foundation
import CoreGraphics
import DedupEngine

/// Authorization states surfaced to the UI. Mirrors `PHAuthorizationStatus` but
/// PhotoKit-free so view models can be tested without the framework.
enum PhotoAuthStatus: Sendable, Equatable {
    case notDetermined
    case denied
    case restricted
    case limited
    case authorized
}

/// Result of a delete request.
enum DeleteOutcome: Sendable, Equatable {
    case completed
    case cancelled       // user dismissed the OS confirmation
}

/// The PhotoKit boundary. View models depend on this protocol (DI) so they can be
/// driven by a mock in tests; the concrete `PhotoLibraryService` wraps PhotoKit.
protocol PhotoLibraryServicing: AnyObject, Sendable {
    var authorizationStatus: PhotoAuthStatus { get }
    func requestAuthorization() async -> PhotoAuthStatus
    /// All image+video assets in the library, lightweight summaries.
    func fetchAssets() async -> [AssetSummary]
    /// Fetch assets incrementally, calling `onPage` after each page of `pageSize` assets.
    /// TDS-209, REQ-127: allows the home grid to display photos as they load rather than
    /// waiting for the full library fetch. The callback may be called on any thread.
    func fetchAssetsIncrementally(pageSize: Int, onPage: @escaping @Sendable ([AssetSummary]) -> Void) async
    /// Summaries for a specific set of local identifiers (share-extension scope).
    func fetchAssets(withIdentifiers ids: [String]) async -> [AssetSummary]
    /// Downscaled grayscale rendition for analysis; network access off by default.
    func loadGrayscaleThumbnail(for id: String, maxDimension: Int) async -> GrayscaleImage?
    /// A display-ready CGImage thumbnail for the review grid.
    func loadDisplayThumbnail(for id: String, maxDimension: Int) async -> CGImage?
    /// Deletes the given assets in a SINGLE PhotoKit change (one OS prompt).
    func deleteAssets(withIdentifiers ids: [String]) async throws -> DeleteOutcome
    /// Registers a callback fired when the library changes (add/remove/edit).
    func observeChanges(_ onChange: @escaping @Sendable () -> Void)
}
