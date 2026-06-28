import Foundation
import SwiftUI

/// App-wide composition root: owns the long-lived services and routes the
/// share-extension handoff (issue 11) into a scoped scan.
@MainActor
final class AppModel: ObservableObject {
    let library: PhotoLibraryServicing
    let store: Store
    let cache: AnalysisCaching?
    let libraryVM: LibraryViewModel
    /// Privacy-preserving observability layer (TASK-M3-005, TDS-021, ADR-M3-002).
    /// Default is a no-op logger; inject a spy for testing.
    let analytics: any ObservabilityLogging

    /// Set when a share-sheet selection should be scanned instead of a bucket.
    @Published var pendingSharedAssetIDs: [String]?

    private let bridge: AppGroupBridge

    /// Production initializer: creates real PhotoKit / Store / Cache / Bridge services.
    init(analytics: any ObservabilityLogging = ObservabilityLogger()) {
        // TDS-208 / REQ-126: register defaults before any setting is read so that a
        // fresh install returns `true` for `junkDetectionEnabled` (default-ON contract).
        AppSettings.registerDefaults()

        let library = PhotoKitLibraryService()
        let store = Store()
        let cache = try? AnalysisCache()
        // TASK-M5-002: Separate BucketMetadataCache store ("ReclaimBrowserMetadata").
        // Graceful degradation: if the container fails to initialize, metadataCache is nil
        // and the cache hydration path in LibraryViewModel is skipped (TDS-063, TDS-110).
        let metadataCache = try? BucketMetadataCache()
        let bridge = AppGroupBridge()
        self.library = library
        self.store = store
        self.cache = cache
        self.analytics = analytics
        self.bridge = bridge
        self.libraryVM = LibraryViewModel(
            library: library,
            store: store,
            cache: cache,
            metadataCache: metadataCache,
            analytics: analytics
        )

        store.start()
        library.observeChanges { [weak self] in
            Task { @MainActor in await self?.handleLibraryChange() }
        }
    }

    /// Testing initializer: all collaborators are injected so no real PhotoKit/Store/Bridge
    /// is required. Used by `ShareExtensionIntegrationTests` (TASK-M3-004, TDS-190).
    init(
        library: PhotoLibraryServicing,
        store: Store,
        bridge: AppGroupBridge,
        analytics: any ObservabilityLogging = ObservabilityLogger()
    ) {
        self.library = library
        self.store = store
        self.cache = nil
        self.analytics = analytics
        self.bridge = bridge
        self.libraryVM = LibraryViewModel(library: library, store: store, cache: nil, useVision: false, analytics: analytics)
    }

    private func handleLibraryChange() async {
        await libraryVM.refresh()
        // Prune cache rows for assets that no longer exist (issue 05).
        if let cache = cache as? AnalysisCache {
            let live = Set(await library.fetchAssets().map(\.id))
            await cache.prune(keeping: live)
        }
    }

    /// Handles `reclaim://share` deep links by consuming the App Group payload.
    func handleURL(_ url: URL) {
        guard url.scheme == AppConfig.urlScheme, url.host == AppConfig.shareHandoffHost else { return }
        consumePendingSelection()
    }

    func consumePendingSelection() {
        if let selection = bridge.consumeSelection(), !selection.assetIdentifiers.isEmpty {
            pendingSharedAssetIDs = selection.assetIdentifiers
        }
    }

    /// Builds a scan view model for a set of shared asset identifiers.
    func makeSharedScanViewModel() async -> ScanViewModel? {
        guard let ids = pendingSharedAssetIDs else { return nil }
        let assets = await library.fetchAssets(withIdentifiers: ids)
        guard !assets.isEmpty else { return nil }
        return libraryVM.makeScanViewModel(for: assets)
    }
}
