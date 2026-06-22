import Foundation

/// Runs a scan over a scope of assets with cancellable progress (issue 02), then
/// hands off a `ReviewViewModel` for the results.
@MainActor
final class ScanViewModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case scanning(fraction: Double)
        /// Progressive results available while scan is still in progress (TASK-M2-010).
        /// `partial` contains the groups finalized so far; `fraction` is overall progress.
        /// TDS-199: groups in `partial` are fully formed — never a partial cluster.
        case streaming(partial: ScanResult, fraction: Double)
        case finished(ScanResult)
        case cancelled
    }

    @Published private(set) var phase: Phase = .idle
    /// Cached so selection state survives view re-evaluation.
    @Published private(set) var reviewVM: ReviewViewModel?

    private let assets: [AssetSummary]
    private let engine: AnalysisEngine
    private let library: PhotoLibraryServicing
    private let store: Store
    /// Observability sink injected from AppModel (TASK-M3-005, TDS-125–TDS-136).
    private let analytics: any ObservabilityLogging
    private var task: Task<Void, Never>?
    private let cancelledFlag = CancelFlag()

    // Streaming state: accumulated partial result and rate-limit timestamp.
    // Both are mutated only from MainActor, so they can be regular vars.
    private var partialResult: ScanResult = .empty
    private var lastEmitDate: Date = .distantPast
    private var scanStartDate: Date = .distantPast

    init(
        assets: [AssetSummary],
        engine: AnalysisEngine,
        library: PhotoLibraryServicing,
        store: Store,
        analytics: any ObservabilityLogging = ObservabilityLogger()
    ) {
        self.assets = assets
        self.engine = engine
        self.library = library
        self.store = store
        self.analytics = analytics
    }

    var scanResult: ScanResult? {
        if case .finished(let r) = phase { return r }
        return nil
    }

    func start() {
        guard task == nil else { return }
        phase = .scanning(fraction: 0)
        partialResult = .empty
        lastEmitDate = .distantPast
        scanStartDate = Date()

        // TDS-125: emit scanStarted before the scan task begins.
        analytics.log(event: .scanStarted, dimensions: [
            .assetScopeSize(.from(assets.count))
        ])

        let engine = self.engine
        let assets = self.assets
        let flag = self.cancelledFlag

        // The `onClusterFinalized` callback is `@Sendable` and called from the scan
        // Task, but it re-dispatches onto MainActor so all mutations are actor-isolated.
        let onClusterFinalized: @Sendable ([ReviewGroup]) -> Void = { [weak self] newGroups in
            guard let self else { return }
            Task { @MainActor in
                guard !flag.isCancelled else { return }
                self.handleClusterFinalized(newGroups)
            }
        }

        task = Task { [weak self] in
            let result = await engine.scan(
                assets: assets,
                progress: { [weak self] progressUpdate in
                    guard let self else { return }
                    Task { @MainActor in
                        guard !flag.isCancelled else { return }
                        // Preserve streaming partial result if we already have one.
                        if case .streaming(let partial, _) = self.phase {
                            self.phase = .streaming(partial: partial, fraction: progressUpdate.fraction)
                        } else {
                            self.phase = .scanning(fraction: progressUpdate.fraction)
                        }
                    }
                },
                isCancelled: { flag.isCancelled },
                onClusterFinalized: StreamingConfig.progressiveResultsEnabled ? onClusterFinalized : nil
            )
            await MainActor.run { [weak self] in
                guard let self else { return }
                if flag.isCancelled {
                    self.phase = .cancelled
                    // TDS-127: scanFailed covers cancellation as a non-completion.
                    self.analytics.log(event: .scanFailed, dimensions: [])
                } else {
                    // TDS-126: emit scanCompleted with duration bucket.
                    let elapsed = Date().timeIntervalSince(self.scanStartDate)
                    self.analytics.log(event: .scanCompleted, dimensions: [
                        .scanDurationBucket(.from(elapsed)),
                        .assetScopeSize(.from(self.assets.count))
                    ])
                    // TDS-128 / TDS-129: emit group and junk counts.
                    let dupGroups = result.groups(in: .duplicates)
                    let junkGroups = result.groups(in: .screenshots) + result.groups(in: .largeVideos)
                    if !dupGroups.isEmpty {
                        self.analytics.log(event: .groupCountProduced(dupGroups.count), dimensions: [])
                    }
                    if !junkGroups.isEmpty {
                        self.analytics.log(event: .junkCountProduced(junkGroups.count), dimensions: [])
                    }
                    // Final result is deterministic for fixed input + config (TDS-199).
                    // Thread analytics into ReviewViewModel for delete-path events (TASK-M3-005).
                    self.reviewVM = ReviewViewModel(scan: result, library: self.library, store: self.store, analytics: self.analytics)
                    self.phase = .finished(result)
                }
            }
        }
    }

    /// Called on MainActor when a cluster is finalized by the engine.
    /// Rate-limits UI updates to avoid thrash (TDS-200).
    private func handleClusterFinalized(_ newGroups: [ReviewGroup]) {
        // Rate-limit: only update if minEmitIntervalMs have passed.
        let now = Date()
        let elapsed = now.timeIntervalSince(lastEmitDate) * 1_000
        let minInterval = Double(StreamingConfig.minEmitIntervalMs)
        guard elapsed >= minInterval || lastEmitDate == .distantPast else { return }
        lastEmitDate = now

        partialResult = partialResult.merging(ScanResult(groups: newGroups))
        let currentFraction: Double
        switch phase {
        case .scanning(let f):   currentFraction = f
        case .streaming(_, let f): currentFraction = f
        default:                 currentFraction = 0
        }
        phase = .streaming(partial: partialResult, fraction: currentFraction)
    }

    func cancel() {
        cancelledFlag.cancel()
        task?.cancel()
        phase = .cancelled
    }

    func makeReviewViewModel() -> ReviewViewModel? { reviewVM }
}

/// Thread-safe cancellation flag shared with the background scan task.
final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
    func cancel() { lock.lock(); cancelled = true; lock.unlock() }
}
