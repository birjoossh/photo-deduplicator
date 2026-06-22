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
    ///   - telemetry: Optional telemetry recorder.
    ///   - progress: Progress callback fired after each asset is analyzed.
    ///   - isCancelled: Cancellation check polled throughout the pipeline.
    ///   - onClusterFinalized: Optional progressive-emit callback fired once per
    ///     finalized cluster. Never fired for a partial cluster (TDS-199).
    ///     The groups array passed to the callback contains only the new groups
    ///     from the just-finalized cluster. The callback must be thread-safe.
    func scan(
        assets: [AssetSummary],
        telemetry: Telemetry? = nil,
        progress: @Sendable (Progress) -> Void = { _ in },
        isCancelled: @Sendable () -> Bool = { false },
        onClusterFinalized: (@Sendable ([ReviewGroup]) -> Void)? = nil
    ) async -> ScanResult {
        let images = assets.filter { $0.mediaKind == .image }
        let byID = Dictionary(uniqueKeysWithValues: assets.map { ($0.id, $0) })

        // Stage 0/1 ingest: dHash + quality per image (reusing fresh cache rows).
        let cachedRows = await cache?.cached(for: images.map(\.id)) ?? [:]
        var fingerprints: [AssetFingerprint] = []
        var quality: [String: Double] = [:]
        var freshEntries: [CachedAnalysis] = []

        var analyzed = 0
        for asset in images {
            if isCancelled() { return .empty }
            analyzed += 1
            progress(Progress(analyzed: analyzed, total: images.count))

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
        if !freshEntries.isEmpty { await cache?.store(freshEntries) }

        // Stage 1: coarse cluster using config-backed thresholds (TDS-064–TDS-068).
        // maxCandidatePairsPerAsset and prefilterSimilarityMin are read from
        // Thresholds — no magic numbers (TDS-103).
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
        if let printer = featurePrinter {
            var refined: [(cluster: [String], confidences: [PairConfidence])] = []
            for cluster in clusters {
                if isCancelled() { return .empty }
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

                let clusterGroups = buildDuplicateGroups(from: members, quality: quality, byID: byID, pairConfidences: confidences)
                duplicateMemberIDs.formUnion(members.map(\.id))
                groups.append(contentsOf: clusterGroups)

                // Progressive emit: fire once per finalized cluster (TDS-198, TDS-199).
                // Membership is locked at this point — TDS-009 guarantees no later change.
                if StreamingConfig.progressiveResultsEnabled,
                   StreamingConfig.emitOnClusterFinalized {
                    onClusterFinalized?(clusterGroups)
                }
            }

            // Junk categories (issue 06) — exclude assets already in a duplicate group
            // so each asset appears once and totals never double-count.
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

            return ScanResult(groups: groups)
        }

        // Non-Stage-2 path (no featurePrinter): build groups without pair confidences.
        // pairConfidences defaults to [] → maxCloseness = 0 → .nearDuplicate (CF-001).
        var duplicateMemberIDs = Set<String>()
        var groups: [ReviewGroup] = []
        for cluster in clusters where cluster.count > 1 {
            let members = cluster.compactMap { byID[$0] }
            guard members.count > 1 else { continue }

            let clusterGroups = buildDuplicateGroups(from: members, quality: quality, byID: byID)
            duplicateMemberIDs.formUnion(members.map(\.id))
            groups.append(contentsOf: clusterGroups)

            // Progressive emit: fire once per finalized cluster (TDS-198, TDS-199).
            // Membership is locked at this point — TDS-009 guarantees no later change.
            if StreamingConfig.progressiveResultsEnabled,
               StreamingConfig.emitOnClusterFinalized {
                onClusterFinalized?(clusterGroups)
            }
        }

        // Junk categories (issue 06) — exclude assets already in a duplicate group
        // so each asset appears once and totals never double-count.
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

        return ScanResult(groups: groups)
    }

    // MARK: - Group building with ranking, classification, and explanation tags

    /// Build `ReviewGroup`s for one finalized cluster.
    ///
    /// This is the only place `ReviewGroup` is constructed for duplicate clusters.
    /// Ranking (TDS-079–TDS-083) runs after all cluster members are known (TDS-081).
    ///
    /// - Parameter pairConfidences: Per-pair confidence records from `splitByFeaturePrint`
    ///   (CF-001, REQ-041, TDS-069, TDS-071). Pass `[]` when Stage-2 is not active;
    ///   `maxCloseness` then falls to 0.0 and the group type defaults to `.nearDuplicate`.
    private func buildDuplicateGroups(
        from members: [AssetSummary],
        quality: [String: Double],
        byID: [String: AssetSummary],
        pairConfidences: [PairConfidence] = []
    ) -> [ReviewGroup] {
        let scored = members.map { (id: $0.id, score: quality[$0.id] ?? 0) }
        let orderedByQuality = members.sorted { (quality[$0.id] ?? 0) > (quality[$1.id] ?? 0) }

        // Compute ranking margin for neutral fallback (TDS-083, TDS-150).
        let sortedScores = scored.map(\.score).sorted(by: >)
        let topScore = sortedScores.first ?? 0
        let secondScore = sortedScores.dropFirst().first ?? 0
        let margin = topScore - secondScore

        // Neutral fallback: if margin < neutralIfMarginBelow, no confident keep (REQ-086).
        let confidenceBucket = ConfidenceBucket.from(margin: margin)
        let keepID: String?
        if confidenceBucket == .neutral {
            keepID = nil   // neutral recommendation
        } else {
            keepID = QualityScore.bestShot(scored) ?? orderedByQuality.first?.id
        }

        // Build explanation tags based on dominant signal.
        let explanationTags = buildExplanationTags(
            members: orderedByQuality,
            keepID: keepID,
            quality: quality
        )

        // Determine group type from maximum intra-cluster feature-print closeness.
        // CF-001 (REQ-041, TDS-037, TDS-069, TDS-071): derive GroupType from pairConfidences
        // threaded in from splitByFeaturePrint. When pairConfidences is empty (Stage-2
        // disabled), maxCloseness falls to 0.0 and the group type defaults to .nearDuplicate,
        // preserving the pre-CF-001 behavior for the dHash-only path.
        let maxCloseness = pairConfidences.map(\.closeness).max() ?? 0.0
        let groupType: GroupType = maxCloseness >= Thresholds.exactDuplicateMin
            ? .exactDuplicate
            : .nearDuplicate

        // Group confidence: use top quality score as a proxy.
        let groupConfidence = topScore

        let keep = keepID
        let preChecked = Set(orderedByQuality.map(\.id)).subtracting(Set([keep].compactMap { $0 }))

        let groupID = "dup-\(keepID ?? orderedByQuality.first?.id ?? UUID().uuidString)"
        let keepRec = KeepRecommendation(
            groupID: groupID,
            keepAssetID: keepID,
            rankingScores: Dictionary(uniqueKeysWithValues: scored.map { ($0.id, $0.score) }),
            confidenceBucket: confidenceBucket,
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
            groupConfidence: groupConfidence,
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
