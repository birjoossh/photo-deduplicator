import Foundation

/// Classifies the relationship between members of a duplicate `ReviewGroup`.
///
/// Maps to the similarity scoring stage output (TDS-037, TDS-069–TDS-071).
/// Used to populate `ReviewGroup.groupType` after similarity scoring.
///
/// Source: `thresholds-v1.json` → `similarity` section.
/// - `exactDuplicate`: pair closeness ≥ `Thresholds.exactDuplicateMin`
/// - `nearDuplicate`: pair closeness ≥ `Thresholds.nearDuplicateMin` and < `exactDuplicateMin`
enum GroupType: String, Sendable, Equatable, CaseIterable {
    /// All members are pixel-identical or differ only by re-compression artefacts.
    /// Maps to `similarity.exact_duplicate_min` in `thresholds-v1.json`.
    case exactDuplicate

    /// Members are visually similar but not byte-identical (burst shots, retakes,
    /// edited copies). Maps to `similarity.near_duplicate_min`.
    case nearDuplicate
}
