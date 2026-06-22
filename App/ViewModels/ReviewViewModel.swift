import Foundation

/// Drives the group review grid: per-photo keep/delete selection, the
/// keep-at-least-one invariant, live running totals, and the batched delete.
/// Pure of any UI; constructed with injected services so it is unit-testable
/// (issues 03 + 04 + 09).
@MainActor
final class ReviewViewModel: ObservableObject {
    @Published private(set) var groups: [ReviewGroup]
    /// Local identifiers currently marked for deletion.
    @Published private(set) var markedForDeletion: Set<String>
    @Published private(set) var isDeleting = false
    @Published var showPaywall = false
    @Published private(set) var lastDeleteOutcome: DeleteOutcome?
    @Published private(set) var deleteError: String?

    /// Per-group expanded state for the large-group UX (TASK-M2-007).
    /// Groups with more than `PresentationConfig.largeGroupCollapseThreshold` members
    /// default to collapsed (`false`). Keyed by `ReviewGroup.id`.
    @Published private(set) var isExpanded: [String: Bool] = [:]

    private let library: PhotoLibraryServicing
    let store: Store
    private let byID: [String: AssetSummary]
    /// Observability sink threaded from AppModel (TASK-M3-005, TDS-130–TDS-136).
    private let analytics: any ObservabilityLogging

    init(
        scan: ScanResult,
        library: PhotoLibraryServicing,
        store: Store,
        analytics: any ObservabilityLogging = ObservabilityLogger()
    ) {
        self.groups = scan.groups
        self.library = library
        self.store = store
        self.analytics = analytics
        self.markedForDeletion = scan.groups.reduce(into: Set<String>()) { acc, g in
            acc.formUnion(g.preCheckedIDs)
        }
        self.byID = Dictionary(
            scan.groups.flatMap { $0.members.map { ($0.id, $0) } },
            uniquingKeysWith: { a, _ in a }
        )
        // Large groups default to collapsed (TASK-M2-007, DECISIONS.md ADR).
        self.isExpanded = scan.groups.reduce(into: [:]) { dict, group in
            dict[group.id] = !group.isLargeGroup
        }
    }

    // MARK: - Expansion (TASK-M2-007)

    /// Toggle collapsed/expanded state for a group card.
    func toggleExpansion(of groupID: String) {
        isExpanded[groupID, default: true].toggle()
    }

    /// Expand all groups — useful after a keep-all action.
    func expand(_ groupID: String) {
        isExpanded[groupID] = true
    }

    // MARK: - Selection

    func isMarked(_ id: String) -> Bool { markedForDeletion.contains(id) }
    func isKept(_ id: String) -> Bool { !markedForDeletion.contains(id) }
    func isSuggestedKeep(_ id: String, in group: ReviewGroup) -> Bool {
        group.suggestedKeepID == id
    }

    /// Toggles a photo's keep/delete state. For duplicate groups the
    /// keep-at-least-one invariant is enforced: the final kept photo in a group
    /// cannot be marked for deletion. Returns false if the toggle was blocked.
    @discardableResult
    func toggle(_ id: String, in group: ReviewGroup) -> Bool {
        if markedForDeletion.contains(id) {
            markedForDeletion.remove(id)
            return true
        }
        // Attempting to mark for deletion.
        if group.category.suggestsKeep {
            let keptInGroup = group.members.filter { !markedForDeletion.contains($0.id) }
            if keptInGroup.count <= 1 {
                // This is the last kept photo — block to preserve ≥1 keep.
                return false
            }
        }
        markedForDeletion.insert(id)
        return true
    }

    // MARK: - Keep override (TASK-M2-009)

    /// Atomically sets `id` as the only kept photo in `group`, marking all other
    /// duplicate-group members for deletion.
    ///
    /// Invariants (TDS-197):
    /// - `ReviewGroup.members` does not change — only `markedForDeletion` changes.
    /// - At least one asset remains kept after this call (keep-at-least-one).
    /// - If `id` is not in `group.members`, this is a no-op.
    func setKeep(_ id: String, in group: ReviewGroup) {
        guard group.category.suggestsKeep else { return }
        guard group.members.contains(where: { $0.id == id }) else { return }

        // Remove all members from markedForDeletion, then re-mark all except `id`.
        let memberIDs = Set(group.members.map(\.id))
        markedForDeletion.subtract(memberIDs)           // first un-mark all
        let toMark = memberIDs.subtracting([id])        // re-mark all except the kept one
        markedForDeletion.formUnion(toMark)
        // id is now the only kept asset — keep-at-least-one is satisfied.

        // TDS-130: emit reviewOverridePerformed when the user explicitly overrides the
        // suggested keep (REQ-038, REQ-035).
        analytics.log(event: .reviewOverridePerformed, dimensions: [])
    }

    // MARK: - Keep-all (TASK-M2-007)

    /// Marks all members of `group` as kept (removes them from `markedForDeletion`).
    ///
    /// Satisfies the "Keep All" affordance in the review grid.
    /// `ReviewGroup.members` does not change (TDS-009, TDS-197).
    func keepAll(in group: ReviewGroup) {
        let memberIDs = Set(group.members.map(\.id))
        markedForDeletion.subtract(memberIDs)
    }

    // MARK: - Totals (live)

    var totalMarkedCount: Int { markedForDeletion.count }

    var totalReclaimableBytes: Int64 {
        markedForDeletion.reduce(Int64(0)) { $0 + (byID[$1]?.byteSize ?? 0) }
    }

    func markedCount(in group: ReviewGroup) -> Int {
        group.members.reduce(0) { $0 + (markedForDeletion.contains($1.id) ? 1 : 0) }
    }

    // MARK: - Delete (single batched PhotoKit change → one OS prompt)

    /// Gates on entitlement, then performs the batched delete. Presents the
    /// paywall instead when the free quota would be exceeded (issue 09).
    func confirmDelete() async {
        let ids = Array(markedForDeletion)
        guard !ids.isEmpty else { return }

        guard store.canDelete(count: ids.count) else {
            // TDS-132: paywallShown emitted when the paywall is triggered at delete moment.
            showPaywall = true
            analytics.log(event: .paywallShown, dimensions: [])
            return
        }

        // TDS-134: deleteConfirmed emitted when the user taps confirm (before execution).
        analytics.log(event: .deleteConfirmed(assetCount: ids.count), dimensions: [])

        isDeleting = true
        deleteError = nil
        defer { isDeleting = false }
        do {
            let outcome = try await library.deleteAssets(withIdentifiers: ids)
            lastDeleteOutcome = outcome
            if outcome == .completed {
                if !store.entitlements.isPro { store.recordFreeDeletes(ids.count) }
                removeDeleted(ids: Set(ids))
            }
        } catch {
            deleteError = error.localizedDescription
            // TDS-136: deleteFailed emitted when the deletion throws (permission error, etc.).
            analytics.log(event: .deleteFailed, dimensions: [])
        }
    }

    /// Emitted by the UI when the user cancels the delete summary sheet without confirming.
    /// TDS-135: deleteCanceled covers the cancel-without-confirm path (REQ-036).
    func cancelDelete() {
        analytics.log(event: .deleteCanceled, dimensions: [])
    }

    /// Emitted by the UI when the delete summary becomes visible.
    /// TDS-131: deleteSummaryShown is the moment the summary screen is presented (REQ-029).
    func deleteSummaryWillAppear() {
        analytics.log(event: .deleteSummaryShown, dimensions: [])
    }

    /// Called by the UI when a purchase completes inside the paywall.
    /// TDS-133: purchaseCompleted records free-to-paid conversion (REQ-031).
    func purchaseCompleted() {
        analytics.log(event: .purchaseCompleted, dimensions: [])
    }

    /// Removes deleted assets from the in-memory groups and refreshes totals
    /// (issue 04 completion handler).
    private func removeDeleted(ids: Set<String>) {
        markedForDeletion.subtract(ids)
        groups = groups.compactMap { group in
            let remaining = group.members.filter { !ids.contains($0.id) }
            // A duplicate group with <2 members left is no longer a group.
            if group.category.suggestsKeep && remaining.count < 2 { return nil }
            if remaining.isEmpty { return nil }
            return ReviewGroup(
                id: group.id,
                category: group.category,
                members: remaining,
                suggestedKeepID: remaining.contains { $0.id == group.suggestedKeepID } ? group.suggestedKeepID : nil,
                preCheckedIDs: group.preCheckedIDs.intersection(Set(remaining.map(\.id))),
                groupType: group.groupType,
                groupConfidence: group.groupConfidence,
                keepRecommendation: group.keepRecommendation,
                groupTags: group.groupTags
            )
        }
        // Re-sync expansion state after groups update.
        let currentGroupIDs = Set(groups.map(\.id))
        isExpanded = isExpanded.filter { currentGroupIDs.contains($0.key) }
    }

    var categoriesPresent: [ReviewCategory] {
        ReviewCategory.allCases.filter { cat in groups.contains { $0.category == cat } }
    }
    func groups(in category: ReviewCategory) -> [ReviewGroup] {
        groups.filter { $0.category == category }
    }
}
