import Foundation

/// The kind of finding a review group represents. Duplicates and each junk
/// category share the same review/selection/delete machinery (issue 06).
enum ReviewCategory: String, Sendable, Hashable, CaseIterable {
    case duplicates
    case screenshots
    case largeVideos

    var title: String {
        switch self {
        case .duplicates: return "Duplicates & Near-Duplicates"
        case .screenshots: return "Screenshots"
        case .largeVideos: return "Large Videos"
        }
    }

    var systemImage: String {
        switch self {
        case .duplicates: return "square.on.square"
        case .screenshots: return "camera.viewfinder"
        case .largeVideos: return "video.fill"
        }
    }

    /// Duplicate groups suggest a best shot to keep; junk categories have no
    /// "keep" — every item is a deletion candidate.
    var suggestsKeep: Bool { self == .duplicates }
}

/// One reviewable group: a duplicate cluster, or a junk bucket (all screenshots /
/// all large videos in scope grouped under one category).
///
/// `members` is immutable after formation (TDS-009). Only `markedForDeletion` in
/// `ReviewViewModel` changes in response to keep-override operations (TDS-197).
struct ReviewGroup: Identifiable, Sendable, Equatable {
    let id: String
    let category: ReviewCategory
    /// Ordered list of group members. Immutable after group formation (TDS-009).
    let members: [AssetSummary]
    /// The asset the engine suggests keeping (highest quality). nil for junk
    /// and for neutral-confidence duplicate groups.
    let suggestedKeepID: String?
    /// Assets pre-marked for deletion when the group first appears.
    let preCheckedIDs: Set<String>

    // MARK: - M2 additions

    /// Exact vs near-duplicate classification (TDS-037, TASK-M2-002).
    /// Nil for junk groups — they have no similarity classification.
    let groupType: GroupType?

    /// Overall confidence of the group's similarity scoring (TDS-038).
    /// Range [0.0, 1.0]. Nil for junk groups.
    let groupConfidence: Double?

    /// The engine's keep recommendation for this group (TDS-040–TDS-044).
    /// Nil for junk groups (they use all-checked semantics instead).
    let keepRecommendation: KeepRecommendation?

    /// Group-level explanation metadata (TDS-039), e.g. `.burstShots`, `.nearDuplicate`.
    let groupTags: [ExplanationTag]

    // MARK: - Initializer

    init(
        id: String,
        category: ReviewCategory,
        members: [AssetSummary],
        suggestedKeepID: String?,
        preCheckedIDs: Set<String>,
        groupType: GroupType? = nil,
        groupConfidence: Double? = nil,
        keepRecommendation: KeepRecommendation? = nil,
        groupTags: [ExplanationTag] = []
    ) {
        self.id = id
        self.category = category
        self.members = members
        self.suggestedKeepID = suggestedKeepID
        self.preCheckedIDs = preCheckedIDs
        self.groupType = groupType
        self.groupConfidence = groupConfidence
        self.keepRecommendation = keepRecommendation
        self.groupTags = groupTags
    }

    // MARK: - Derived

    /// Bytes that would be freed if every currently-pre-checked asset is deleted.
    var preCheckedBytes: Int64 {
        members.filter { preCheckedIDs.contains($0.id) }.reduce(0) { $0 + $1.byteSize }
    }

    /// True when this group has more members than `PresentationConfig.largeGroupCollapseThreshold`.
    /// Large groups default to collapsed in the review UI (TASK-M2-007).
    var isLargeGroup: Bool {
        members.count > PresentationConfig.largeGroupCollapseThreshold
    }
}

/// The full outcome of scanning a scope.
struct ScanResult: Sendable, Equatable {
    var groups: [ReviewGroup]

    static let empty = ScanResult(groups: [])
    var isEmpty: Bool { groups.isEmpty }

    var categoriesPresent: [ReviewCategory] {
        ReviewCategory.allCases.filter { cat in groups.contains { $0.category == cat } }
    }

    func groups(in category: ReviewCategory) -> [ReviewGroup] {
        groups.filter { $0.category == category }
    }

    /// Merge incremental partial results into a combined result.
    /// Used by the streaming phase to accumulate emitted clusters (TDS-198).
    func merging(_ other: ScanResult) -> ScanResult {
        ScanResult(groups: groups + other.groups)
    }
}
