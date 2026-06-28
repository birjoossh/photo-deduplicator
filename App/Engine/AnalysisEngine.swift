import Foundation
import DedupEngine

// MARK: - Injected collaborators (protocols → unit-testable without PhotoKit/Vision)

/// Loads a downscaled grayscale rendition for analysis.
protocol ThumbnailLoading: Sendable {
    func grayscaleThumbnail(for id: String) async -> GrayscaleImage?
}

/// Stage-2 precision: feature-print distance between two assets (Vision in
/// production, a stub in tests). Returns nil when a print can't be computed.
protocol FeaturePrinting: Sendable {
    func featureDistance(_ a: String, _ b: String) async -> Float?
}

/// One persisted analysis row, framework-free for testability.
struct CachedAnalysis: Sendable, Equatable {
    let id: String
    let dHash: UInt64
    let quality: Double
    let featurePrintData: Data?
    let junkFlags: Int
    let modificationDate: Date
}

/// Persistence boundary for incremental re-scans (issue 05).
protocol AnalysisCaching: Sendable {
    func cached(for ids: [String]) async -> [String: CachedAnalysis]
    func store(_ entries: [CachedAnalysis]) async
}

// MARK: - Pair confidence and similarity scoring (TASK-M2-002)

/// Per-pair confidence record. Carries per-method scores for debugging/tuning (TDS-072).
struct PairConfidence: Sendable {
    let assetAID: String
    let assetBID: String
    /// Feature-print distance [0, 1]; 0 = identical, 1 = maximally different.
    let featurePrintDistance: Float
    /// Normalized closeness derived from feature-print distance: 1 - distance.
    var closeness: Double { Double(1.0 - featurePrintDistance) }
    /// dHash Hamming distance in bits [0, 64].
    let hammingDistance: Int
    /// Similarity classification based on `Thresholds`.
    let pairType: PairType

    enum PairType: Sendable, Equatable {
        case exactDuplicate
        case nearDuplicate
        case weak  // below `weakPairRejectBelow` — dropped from grouping
    }

    /// Classify a pair from its feature-print distance and thresholds.
    static func classify(featurePrintDistance distance: Float, hammingDistance: Int) -> PairType {
        let closeness = Double(1.0 - distance)
        if closeness < Thresholds.weakPairRejectBelow {
            return .weak
        } else if closeness >= Thresholds.exactDuplicateMin {
            return .exactDuplicate
        } else {
            return .nearDuplicate
        }
    }
}

// MARK: - Engine

/// Orchestrates the tiered hybrid pipeline (TDS §4): ingest → dHash cluster →
/// optional Vision confirmation → best-shot + junk. Depends only on injected
/// protocols + the pure `DedupEngine`, so the whole pipeline is unit-testable.
struct AnalysisEngine: Sendable {
    let thumbnailLoader: ThumbnailLoading
    var featurePrinter: FeaturePrinting?    // nil disables Stage-2
    var cache: AnalysisCaching?             // nil disables incremental cache

    /// Floor closeness for dHash-formed clusters (TDS-215, TASK-M6-001).
    ///
    /// Any cluster that survived dHash clustering passed `Thresholds.hammingThreshold`
    /// (8 bits out of 64). The worst-case closeness for a surviving cluster is:
    ///   1 - hammingThreshold/64 = 1 - 8/64 = 0.875
    /// This is above `Thresholds.confidenceBucketMediumMin` (0.82), so any dHash-formed
    /// cluster maps to at least `.medium` similarity confidence → preselection enabled.
    ///
    /// This constant tracks `Thresholds.hammingThreshold` automatically so that if the
    /// threshold is tightened, the floor rises accordingly.
    private let dHashClusterCloseness: Double = 1.0 - Double(Thresholds.hammingThreshold) / 64.0

    struct Progress: Sendable {
        var analyzed: Int
        var total: Int
        var fraction: Double { total == 0 ? 1 : Double(analyzed) / Double(total) }
    }

    /// Number of assets that had to be freshly analyzed in the last scan
    /// (exposed for the incremental-rescan timing/instrumentation in issue 05).
    final class Telemetry: @unchecked Sendable {
        private(set) var freshlyAnalyzed = 0
        private(set) var reusedFromCache = 0
        let lock = NSLock()
        func recordFresh() { lock.lock(); freshlyAnalyzed += 1; lock.unlock() }
        func recordReused() { lock.lock(); reusedFromCache += 1; lock.unlock() }
    }

    /// Run the full scan pipeline.
    ///
    /// - Parameters:
    ///   - assets: The assets to analyze.
    ///   - junkDetectionEnabled: When false, screenshot and large-video junk groups are
    ///     suppressed entirely. Duplicate detection is unaffected (TDS-208, REQ-126).
    ///   - telemetry: Optional telemetry recorder.
    ///   - progress: Progress callback fired after each asset is analyzed.
    ///   - isCancelled: Cancellation check polled throughout the pipeline.
    ///   - onClusterFinalized: Optional progressive-emit callback fired once per
    ///     finalized cluster. Never fired for a partial cluster (TDS-199).
    ///     The groups array passed to the callback contains only the new groups
    ///     from the just-finalized cluster. The callback must be thread-safe.
    func scan(
        assets: [AssetSummary],
        junkDetectionEnabled: Bool = true,
        telemetry: Telemetry? = nil,
        progress: @Sendable (Progress) -> Void = { _ in },
        isCancelled: @Sendable () -> Bool = { false },
        onClusterFinalized: (@Sendable ([ReviewGroup]) -> Void)? = nil
    ) async -> ScanResult {
        // TDS-201, TDS-202: Sort ascending by creationDate before ingest.
        // DuplicateClusterer uses its own ascending sort internally, but for the
        // progressive finalization rule we need ascending order in the ingest loop
        // so scanHead advances monotonically and the TDS-202 time-window check is correct.
        let images = assets.filter { $0.mediaKind == .image }
            .sorted { $0.creationDate < $1.creationDate }
        let byID = Dictionary(uniqueKeysWithValues: assets.map { ($0.id, $0) })

        // Stage 0/1 ingest: dHash + quality per image (reusing fresh cache rows).
        let cachedRows = await cache?.cached(for: images.map(\.id)) ?? [:]
        var fingerprints: [AssetFingerprint] = []
        var quality: [String: Double] = [:]
        var freshEntries: [CachedAnalysis] = []
        // Track which cluster member-sets have already been emitted mid-ingest (TDS-202).
        // Keyed by sorted, joined member IDs for deterministic identity.
        var emittedClusterKeys: Set<String> = []

        let totalImages = images.count
        var analyzed = 0
        let subBatchSize = StreamingConfig.ingestSubBatchSize

        // Process in ascending-date sub-batches of `ingestSubBatchSize` (TDS-201).
        // After each sub-batch, cluster accumulated fingerprints and emit finalizable
        // clusters using the burst-safe time-window rule (TDS-202).
        var batchStart = 0
        while batchStart < images.count {
            let batchEnd = min(batchStart + subBatchSize, images.count)
            let batch = images[batchStart..<batchEnd]

            // Ingest this sub-batch.
            for asset in batch {
                if isCancelled() { return .empty }
                analyzed += 1
                progress(Progress(analyzed: analyzed, total: totalImages))

                if let row = cachedRows[asset.id], row.modificationDate == asset.modificationDate {
                    fingerprints.append(fingerprint(asset, hash: row.dHash))
                    quality[asset.id] = row.quality
                    telemetry?.recordReused()
                    continue
                }

                guard let image = await thumbnailLoader.grayscaleThumbnail(for: asset.id) else {
                    telemetry?.recordFresh()
                    continue
                }
                let hash = DHash.compute(image)
                let q = QualityScore.score(image: image, pixelWidth: asset.pixelWidth, pixelHeight: asset.pixelHeight)
                fingerprints.append(fingerprint(asset, hash: hash.value))
                quality[asset.id] = q
                freshEntries.append(CachedAnalysis(
                    id: asset.id, dHash: hash.value, quality: q,
                    featurePrintData: nil,
                    junkFlags: junkFlags(for: asset),
                    modificationDate: asset.modificationDate
                ))
                telemetry?.recordFresh()
            }

            // Mid-ingest progressive emission: only if there is a next batch to process
            // AND progressive results are enabled. On the final sub-batch we fall through
            // to the post-loop pass which emits everything without finalization gating.
            let isLastBatch = batchEnd >= images.count
            if !isLastBatch, StreamingConfig.progressiveResultsEnabled,
               StreamingConfig.emitOnClusterFinalized,
               let emit = onClusterFinalized {
                // Cluster accumulated fingerprints and check finalizability (TDS-202).
                let midClusters = DuplicateClusterer.cluster(
                    fingerprints,
                    hammingThreshold: Thresholds.hammingThreshold,
                    timeWindow: Thresholds.timeWindow
                )
                // The scan head is the creationDate of the last fingerprinted asset
                // (ascending order guarantees this is the latest date seen so far).
                let scanHead = fingerprints.last?.creationDate ?? .distantPast
                // Collect burstIDs of assets fingerprinted within timeWindow of scanHead.
                let recentWindow = Thresholds.timeWindow
                let recentBurstIDs: Set<String> = Set(fingerprints.compactMap { fp -> String? in
                    guard scanHead.timeIntervalSince(fp.creationDate) <= recentWindow else { return nil }
                    return fp.burstID
                }.compactMap { $0 })

                // Build a fingerprint lookup for O(1) access in the cluster loop.
                let fpByID: [String: AssetFingerprint] = Dictionary(
                    fingerprints.map { ($0.id, $0) },
                    uniquingKeysWith: { a, _ in a }
                )

                for cluster in midClusters where cluster.count > 1 {
                    let clusterKey = cluster.sorted().joined(separator: ":")
                    guard !emittedClusterKeys.contains(clusterKey) else { continue }

                    // TDS-202 burst-safe finalization rule:
                    // A cluster is finalizable when:
                    //   1. The gap between scanHead and the cluster's latest member date
                    //      exceeds timeWindow (no new time-adjacent members can join), AND
                    //   2. No open burst ID from the cluster's members appears in the
                    //      recently-seen assets (no burst extension can pull in new members).
                    let clusterMaxDate = cluster.compactMap { fpByID[$0]?.creationDate }.max() ?? .distantPast
                    let clusterBurstIDs: Set<String> = Set(cluster.compactMap { fpByID[$0]?.burstID })

                    let isTimeWindowClosed = scanHead.timeIntervalSince(clusterMaxDate) > Thresholds.timeWindow
                    let hasOpenBurst = !clusterBurstIDs.isDisjoint(with: recentBurstIDs)

                    guard isTimeWindowClosed && !hasOpenBurst else { continue }

                    // This cluster is finalizable — emit it now (dHash-only; Vision deferred
                    // to the final pass for performance. ADR-M4-001).
                    let members = cluster.compactMap { byID[$0] }
                    guard members.count > 1 else { continue }
                    // TASK-M6-001: pass dHashClusterCloseness as maxPairCloseness for the
                    // dHash-only mid-ingest path (no Vision confirmation yet; ADR-M4-001).
                    let clusterGroups = buildDuplicateGroups(
                        from: members, quality: quality, byID: byID,
                        maxPairCloseness: dHashClusterCloseness
                    )
                    emit(clusterGroups)
                    emittedClusterKeys.insert(clusterKey)
                }
            }

            batchStart = batchEnd
        }

        if !freshEntries.isEmpty { await cache?.store(freshEntries) }

        // Final post-loop pass: cluster all fingerprints, run Stage-2 Vision on
        // non-emitted clusters, then emit remaining clusters unconditionally (TDS-202).
        var clusters = DuplicateClusterer.cluster(
            fingerprints,
            hammingThreshold: Thresholds.hammingThreshold,
            timeWindow: Thresholds.timeWindow
        )

        // Stage 2: Vision confirmation splits within each cluster only (TDS-071).
        // Pair confidence is recorded per pair for debugging and tuning (TDS-072).
        // Pairs below `weak_pair_reject_below` are dropped from grouping (TDS-073).
        // CF-001: capture pair confidences per subcluster so buildDuplicateGroups can
        // derive the correct GroupType from maxCloseness (REQ-041, TDS-069, TDS-071).
        // ADR-M4-001: Vision runs on the final pass only; mid-ingest emitted clusters
        // are dHash-only. The final ScanResult is fully Vision-refined.
        if let printer = featurePrinter {
            var refined: [(cluster: [String], confidences: [PairConfidence])] = []
            for cluster in clusters {
                if isCancelled() {
                    // KNOWN LIMITATION: external Task cancellation during the Vision pass returns
                    // .empty, discarding any groups refined so far. The supported cancel path is
                    // ScanViewModel.cancel(), which captures partialResult from mid-ingest
                    // onClusterFinalized callbacks BEFORE the Vision pass runs and correctly routes
                    // to .partial. External Task cancellation (e.g. Swift concurrency cooperative
                    // cancellation) mid-Vision is NOT a supported path — callers must use
                    // ScanViewModel.cancel() to retain partial results.
                    // A proper fix (retaining Vision-pass partial results through external
                    // cancellation) is deferred post-M4. (TDS-205, REQ-118, FINDING-003)
                    return .empty
                }
                let (subclusters, clusterConfidences) = await splitByFeaturePrint(cluster, printer: printer, byID: byID)
                for subcluster in subclusters {
                    let subSet = Set(subcluster)
                    let scopedConfidences = clusterConfidences.filter {
                        subSet.contains($0.assetAID) && subSet.contains($0.assetBID)
                    }
                    refined.append((cluster: subcluster, confidences: scopedConfidences))
                }
            }
            clusters = refined.filter { $0.cluster.count > 1 }.map(\.cluster)

            // Build duplicate groups for Stage-2 path with confidence threading.
            var duplicateMemberIDs = Set<String>()
            var groups: [ReviewGroup] = []
            for (subcluster, confidences) in refined where subcluster.count > 1 {
                let members = subcluster.compactMap { byID[$0] }
                guard members.count > 1 else { continue }

                // TASK-M6-001: pass maxPairCloseness from Stage-2 pair confidences (TDS-215).
                let clusterGroups = buildDuplicateGroups(
                    from: members, quality: quality, byID: byID,
                    pairConfidences: confidences,
                    maxPairCloseness: confidences.map(\.closeness).max() ?? 0.0
                )
                duplicateMemberIDs.formUnion(members.map(\.id))
                groups.append(contentsOf: clusterGroups)

                // Emit non-already-emitted clusters on the final pass (TDS-199, TDS-202).
                // Previously-emitted clusters are still included in the final ScanResult
                // so the complete result is always authoritative.
                let clusterKey = subcluster.sorted().joined(separator: ":")
                if StreamingConfig.progressiveResultsEnabled,
                   StreamingConfig.emitOnClusterFinalized,
                   !emittedClusterKeys.contains(clusterKey) {
                    onClusterFinalized?(clusterGroups)
                    emittedClusterKeys.insert(clusterKey)
                }
            }

            // Junk categories (issue 06) — exclude assets already in a duplicate group
            // so each asset appears once and totals never double-count.
            // TDS-208 / REQ-126: junk groups suppressed when toggle is off.
            if junkDetectionEnabled {
                let screenshots = assets.filter {
                    $0.isScreenshot && !duplicateMemberIDs.contains($0.id)
                }
                if !screenshots.isEmpty {
                    let junkGroup = junkGroup(.screenshots, members: screenshots)
                    groups.append(junkGroup)
                }
                let largeVideos = assets.filter {
                    $0.mediaKind == .video && $0.byteSize > Thresholds.largeVideoBytes
                }
                if !largeVideos.isEmpty {
                    let junkGroup = junkGroup(.largeVideos, members: largeVideos)
                    groups.append(junkGroup)
                }
            }

            return ScanResult(groups: groups)
        }

        // Non-Stage-2 path (no featurePrinter): build groups without pair confidences.
        // pairConfidences defaults to [] → maxCloseness = 0 → .nearDuplicate (CF-001).
        var duplicateMemberIDs = Set<String>()
        var groups: [ReviewGroup] = []
        for cluster in clusters where cluster.count > 1 {
            let members = cluster.compactMap { byID[$0] }
            guard members.count > 1 else { continue }

            // TASK-M6-001: pass dHashClusterCloseness as maxPairCloseness for the dHash-only path.
            let clusterGroups = buildDuplicateGroups(
                from: members, quality: quality, byID: byID,
                maxPairCloseness: dHashClusterCloseness
            )
            duplicateMemberIDs.formUnion(members.map(\.id))
            groups.append(contentsOf: clusterGroups)

            // Emit non-already-emitted clusters on the final pass (TDS-199, TDS-202).
            let clusterKey = cluster.sorted().joined(separator: ":")
            if StreamingConfig.progressiveResultsEnabled,
               StreamingConfig.emitOnClusterFinalized,
               !emittedClusterKeys.contains(clusterKey) {
                onClusterFinalized?(clusterGroups)
                emittedClusterKeys.insert(clusterKey)
            }
        }

        // Junk categories (issue 06) — exclude assets already in a duplicate group
        // so each asset appears once and totals never double-count.
        // TDS-208 / REQ-126: junk groups suppressed when toggle is off.
        if junkDetectionEnabled {
            let screenshots = assets.filter {
                $0.isScreenshot && !duplicateMemberIDs.contains($0.id)
            }
            if !screenshots.isEmpty {
                let junkGroup = junkGroup(.screenshots, members: screenshots)
                groups.append(junkGroup)
            }
            let largeVideos = assets.filter {
                $0.mediaKind == .video && $0.byteSize > Thresholds.largeVideoBytes
            }
            if !largeVideos.isEmpty {
                let junkGroup = junkGroup(.largeVideos, members: largeVideos)
                groups.append(junkGroup)
            }
        }

        return ScanResult(groups: groups)
    }

    // MARK: - Group building with ranking, classification, and explanation tags

    /// Build `ReviewGroup`s for one finalized cluster.
    ///
    /// This is the only place `ReviewGroup` is constructed for duplicate clusters.
    /// Ranking (TDS-079–TDS-083) runs after all cluster members are known (TDS-081).
    ///
    /// - Parameter pairConfidences: Per-pair confidence records from `splitByFeaturePrint`
    ///   (CF-001, REQ-041, TDS-069, TDS-071). Pass `[]` when Stage-2 is not active.
    ///   The caller computes closeness from these for the Stage-2 path.
    /// - Parameter maxPairCloseness: The highest pairwise similarity closeness available
    ///   for this cluster. Provided by the caller:
    ///   - Stage-2 path: `pairConfidences.map(\.closeness).max() ?? 0.0`
    ///   - dHash-only path: `dHashClusterCloseness` (floor derived from hammingThreshold)
    ///   This value gates `keepID` and `preCheckedIDs` via `groupSimilarityConfidence`
    ///   (TDS-215, TDS-216). It is NOT derived from ranking margin.
    private func buildDuplicateGroups(
        from members: [AssetSummary],
        quality: [String: Double],
        byID: [String: AssetSummary],
        pairConfidences: [PairConfidence] = [],
        maxPairCloseness: Double = 0.0
    ) -> [ReviewGroup] {
        let scored = members.map { (id: $0.id, score: quality[$0.id] ?? 0) }
        let orderedByQuality = members.sorted { (quality[$0.id] ?? 0) > (quality[$1.id] ?? 0) }

        // Compute ranking margin and ranking confidence (TDS-083, TDS-150).
        // confidenceBucket governs explanation/labeling only (TDS-009, TDS-083, TDS-104).
        // It must NOT gate preselection (TDS-215, TDS-216). REQ-086 guard uses
        // groupSimilarityConfidence derived from maxPairCloseness instead.
        let sortedScores = scored.map(\.score).sorted(by: >)
        let topScore = sortedScores.first ?? 0
        let secondScore = sortedScores.dropFirst().first ?? 0
        let margin = topScore - secondScore
        let confidenceBucket = ConfidenceBucket.from(margin: margin)

        // TASK-M6-001 / TDS-215: Derive group similarity confidence from maxPairCloseness,
        // NOT from the ranking margin. This separates the two concepts:
        //   - confidenceBucket (from margin): governs ranking explanation/labeling
        //   - groupSimilarityConfidence (from closeness): governs preselection gating
        let groupSimilarityConfidence = ConfidenceBucket.from(closeness: maxPairCloseness)

        // TASK-M6-001 / TDS-216 / REQ-128: Gate keepID on groupSimilarityConfidence.
        // For confidently-duplicate groups, always pick a deterministic keep — even when
        // the quality scores are nearly equal (ranking margin ≈ 0).
        // REQ-086: genuinely low-similarity groups (.neutral) stay neutral — no keep, no preselection.
        let keepID: String?
        if groupSimilarityConfidence == .neutral {
            keepID = nil   // REQ-086: no keep for genuinely uncertain groups
        } else {
            // Deterministic keep: best quality first; tiebreak by byteSize desc, creationDate desc, id asc.
            let bestByQuality = QualityScore.bestShot(scored)
            if let best = bestByQuality {
                keepID = best
            } else {
                // All quality scores equal — apply deterministic tiebreak (TDS-191).
                let tiebroken = orderedByQuality.sorted { a, b in
                    if a.byteSize != b.byteSize { return a.byteSize > b.byteSize }
                    if a.creationDate != b.creationDate { return a.creationDate > b.creationDate }
                    return a.id < b.id
                }
                keepID = tiebroken.first?.id
            }
        }

        // Build explanation tags based on dominant ranking signal (TDS-044).
        let explanationTags = buildExplanationTags(
            members: orderedByQuality,
            keepID: keepID,
            quality: quality
        )

        // Determine group type from maxPairCloseness (replaces the per-pair max() inside
        // the function body). CF-001 (REQ-041, TDS-037, TDS-069, TDS-071): when
        // maxPairCloseness is 0.0 (dHash-only path), group type defaults to .nearDuplicate,
        // preserving the pre-CF-001 behavior.
        let groupType: GroupType = maxPairCloseness >= Thresholds.exactDuplicateMin
            ? .exactDuplicate
            : .nearDuplicate

        // groupConfidence reflects similarity closeness (TDS-215), not ranking quality.
        let groupConfidence = maxPairCloseness

        let keep = keepID
        // TASK-M6-001 / TDS-216 / REQ-086: Gate preCheckedIDs on groupSimilarityConfidence,
        // NOT on confidenceBucket (the ranking signal).
        // NOTE: junkGroup(...) uses all-checked semantics by design — do NOT change it.
        let preChecked: Set<String>
        switch groupSimilarityConfidence {
        case .neutral:
            preChecked = []    // REQ-086: never present uncertain suggestion as certainty
        case .low, .medium, .high:
            // Any pair that clears confidenceBucketLowMin (0.70) is genuinely similar.
            // Pre-check all non-keep members so the best copy is accepted by default (REQ-128).
            preChecked = Set(orderedByQuality.map(\.id)).subtracting(Set([keep].compactMap { $0 }))
        }

        let groupID = "dup-\(keepID ?? orderedByQuality.first?.id ?? UUID().uuidString)"
        let keepRec = KeepRecommendation(
            groupID: groupID,
            keepAssetID: keepID,
            rankingScores: Dictionary(uniqueKeysWithValues: scored.map { ($0.id, $0.score) }),
            confidenceBucket: confidenceBucket,   // ranking label — unchanged meaning
            explanationTags: explanationTags
        )

        // Detect burst shots for group tag.
        let hasBurst = members.compactMap(\.burstID).count > 0
        var groupTags: [ExplanationTag] = hasBurst ? [.burstShots] : []
        if groupType == .nearDuplicate { groupTags.append(.nearDuplicate) }

        return [ReviewGroup(
            id: groupID,
            category: .duplicates,
            members: orderedByQuality,
            suggestedKeepID: keep,
            preCheckedIDs: preChecked,
            groupType: groupType,
            groupConfidence: groupConfidence,   // now similarity closeness (TDS-215)
            keepRecommendation: keepRec,
            groupTags: groupTags
        )]
    }

    /// Derive explanation tags for the keep recommendation based on which quality
    /// signal dominates (TDS-044). Only uses signals that `QualityScore` actually computes.
    private func buildExplanationTags(
        members: [AssetSummary],   // sorted by quality descending
        keepID: String?,
        quality: [String: Double]
    ) -> [ExplanationTag] {
        guard let keepID,
              let keepAsset = members.first(where: { $0.id == keepID }),
              members.count > 1 else {
            return []
        }

        let others = members.filter { $0.id != keepID }

        // Compare sharpness (via quality score proxy) and resolution.
        let keepScore = quality[keepID] ?? 0
        let topOtherScore = others.compactMap { quality[$0.id] }.max() ?? 0
        let keepPixels = keepAsset.pixelCount
        let maxOtherPixels = others.map(\.pixelCount).max() ?? 0

        var tags: [ExplanationTag] = []

        // Sharpness dominates (weight 0.7 per QualityScore); check if keep wins on pixels too.
        if keepPixels > maxOtherPixels && keepScore > topOtherScore {
            tags.append(.betterOverall)
        } else if keepPixels > maxOtherPixels {
            tags.append(.higherResolution)
        } else if keepScore > topOtherScore {
            tags.append(.sharper)
        } else {
            tags.append(.betterOverall)
        }

        return tags
    }

    // MARK: - Helpers

    private func fingerprint(_ asset: AssetSummary, hash: UInt64) -> AssetFingerprint {
        AssetFingerprint(
            id: asset.id,
            hash: PerceptualHash(value: hash),
            creationDate: asset.creationDate,
            burstID: asset.burstID
        )
    }

    private func junkFlags(for asset: AssetSummary) -> Int {
        var flags = 0
        if asset.isScreenshot { flags |= JunkFlags.screenshot }
        if asset.mediaKind == .video, asset.byteSize > Thresholds.largeVideoBytes {
            flags |= JunkFlags.largeVideo
        }
        return flags
    }

    private func junkGroup(_ category: ReviewCategory, members: [AssetSummary]) -> ReviewGroup {
        let ordered = members.sorted { $0.byteSize > $1.byteSize }
        return ReviewGroup(
            id: "junk-\(category.rawValue)",
            category: category,
            members: ordered,
            suggestedKeepID: nil,
            preCheckedIDs: Set(ordered.map(\.id))   // all junk pre-checked for deletion
        )
    }

    /// Splits one Stage-1 cluster into connected components where intra-pair
    /// feature-print distance is within `clusterLinkMin` (TDS-073, TASK-M2-002).
    /// Pairs below `weakPairRejectBelow` are dropped.
    /// Returns subclusters and per-pair confidence records (for tuning, TDS-072).
    private func splitByFeaturePrint(
        _ cluster: [String],
        printer: FeaturePrinting,
        byID: [String: AssetSummary]
    ) async -> ([[String]], [PairConfidence]) {
        guard cluster.count > 1 else { return ([cluster], []) }
        var uf = SplitUnionFind(ids: cluster)
        var pairConfidences: [PairConfidence] = []

        // Build fingerprints for Hamming distance logging.
        for i in 0..<cluster.count {
            for j in (i + 1)..<cluster.count {
                guard let d = await printer.featureDistance(cluster[i], cluster[j]) else { continue }
                let closeness = Double(1.0 - d)

                // Record per-pair confidence for debugging (TDS-072).
                let hd = 0 // Hamming distance not available here; would need fingerprints in scope
                let pairType = PairConfidence.classify(featurePrintDistance: d, hammingDistance: hd)
                pairConfidences.append(PairConfidence(
                    assetAID: cluster[i],
                    assetBID: cluster[j],
                    featurePrintDistance: d,
                    hammingDistance: hd,
                    pairType: pairType
                ))

                // Only link pairs at or above cluster_link_min; drop weak pairs (TDS-073).
                if closeness >= Thresholds.clusterLinkMin {
                    uf.union(cluster[i], cluster[j])
                }
            }
        }
        return (uf.components(), pairConfidences)
    }
}

/// Small union-find over string ids for Stage-2 cluster splitting.
private struct SplitUnionFind {
    private var parent: [String: String] = [:]
    init(ids: [String]) { for id in ids { parent[id] = id } }
    mutating func find(_ x: String) -> String {
        var root = x
        while let p = parent[root], p != root { root = p }
        var cur = x
        while let p = parent[cur], p != root { parent[cur] = root; cur = p }
        return root
    }
    mutating func union(_ a: String, _ b: String) {
        let ra = find(a), rb = find(b)
        if ra != rb { parent[ra] = rb }
    }
    mutating func components() -> [[String]] {
        var groups: [String: [String]] = [:]
        for id in parent.keys { groups[find(id), default: []].append(id) }
        return Array(groups.values)
    }
}
