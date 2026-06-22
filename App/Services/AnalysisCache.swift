import Foundation
import SwiftData

/// SwiftData-backed implementation of `AnalysisCaching` (issue 05). An actor so
/// its non-Sendable `ModelContext` is confined to one isolation domain and can be
/// safely used from the background scan task.
actor AnalysisCache: AnalysisCaching {
    private let container: ModelContainer
    private var context: ModelContext

    /// Production store on disk in Application Support.
    init() throws {
        let config = ModelConfiguration("ReclaimAnalysis", isStoredInMemoryOnly: false)
        self.container = try ModelContainer(for: AssetAnalysis.self, configurations: config)
        self.context = ModelContext(container)
    }

    /// In-memory store for tests.
    init(inMemory: Bool) throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: inMemory)
        self.container = try ModelContainer(for: AssetAnalysis.self, configurations: config)
        self.context = ModelContext(container)
    }

    func cached(for ids: [String]) async -> [String: CachedAnalysis] {
        guard !ids.isEmpty else { return [:] }
        let idSet = Set(ids)
        let descriptor = FetchDescriptor<AssetAnalysis>(
            predicate: #Predicate { idSet.contains($0.localIdentifier) }
        )
        guard let rows = try? context.fetch(descriptor) else { return [:] }
        var out: [String: CachedAnalysis] = [:]
        for row in rows {
            out[row.localIdentifier] = CachedAnalysis(
                id: row.localIdentifier,
                dHash: row.dHash,
                quality: row.qualityScore,
                featurePrintData: row.featurePrintData,
                junkFlags: row.junkFlags,
                modificationDate: row.modificationDate
            )
        }
        return out
    }

    func store(_ entries: [CachedAnalysis]) async {
        guard !entries.isEmpty else { return }
        for entry in entries {
            // Upsert by unique localIdentifier.
            let id = entry.id
            let descriptor = FetchDescriptor<AssetAnalysis>(
                predicate: #Predicate { $0.localIdentifier == id }
            )
            if let existing = try? context.fetch(descriptor).first {
                existing.dHashBitPattern = Int(bitPattern: UInt(entry.dHash))
                existing.qualityScore = entry.quality
                existing.featurePrintData = entry.featurePrintData ?? existing.featurePrintData
                existing.junkFlags = entry.junkFlags
                existing.modificationDate = entry.modificationDate
                existing.analyzedAt = .now
            } else {
                context.insert(AssetAnalysis(
                    localIdentifier: entry.id,
                    dHash: entry.dHash,
                    featurePrintData: entry.featurePrintData,
                    qualityScore: entry.quality,
                    junkFlags: entry.junkFlags,
                    modificationDate: entry.modificationDate
                ))
            }
        }
        try? context.save()
    }

    /// Removes cache rows for assets no longer in the library (ChangeObserver).
    func prune(keeping liveIDs: Set<String>) async {
        let descriptor = FetchDescriptor<AssetAnalysis>()
        guard let rows = try? context.fetch(descriptor) else { return }
        for row in rows where !liveIDs.contains(row.localIdentifier) {
            context.delete(row)
        }
        try? context.save()
    }

    func count() async -> Int {
        (try? context.fetchCount(FetchDescriptor<AssetAnalysis>())) ?? 0
    }
}
