# Milestone M6 Review Feedback

## Metadata
- Milestone ID: M6
- Task: TASK-M6-001
- Iteration: 1
- Reviewer: review-agent
- Reviewed artifacts:
  - `workflow/milestone-M6.plan.md`
  - `workflow/milestone-M6.implementation.md`
  - `App/Engine/AnalysisEngine.swift`
  - `App/Models/KeepRecommendation.swift`
  - `Tests/ReclaimTests/ConfidencePreselectionTests.swift`
  - `Tests/ReclaimTests/ExplanationTagTests.swift`
  - `DedupEngine/Sources/DedupEngine/Thresholds.swift`
  - `tds.md` §19
- Outcome: approved_with_minor_notes

---

## Summary

The M6 implementation correctly separates ranking confidence (governing explanation labels) from similarity confidence (governing preselection gating), which is the root cause identified in TDS-215. All three `buildDuplicateGroups` call sites pass the correct `maxPairCloseness` value. The `dHashClusterCloseness` constant (0.875) correctly maps to `.medium` — above `confidenceBucketMediumMin` (0.82) and below `confidenceBucketHighMin` (0.92) — ensuring dHash-formed clusters always enable preselection without triggering the REQ-086 neutral guard. The REQ-086 neutral guard is preserved for genuinely low-similarity groups (closeness < 0.70). Tests are correctly rewritten to encode the fixed behavior, not the bug. One low-severity finding exists: `pairConfidences` is now an unused parameter inside `buildDuplicateGroups` (only retained in the signature for API continuity), and a stale inline comment on the non-Stage-2 path misstates the `maxCloseness = 0` reasoning that no longer applies. Neither blocks approval.

---

## Findings

### Finding 1

- Severity: low
- Type: style / maintainability
- Files: `App/Engine/AnalysisEngine.swift:413`, `App/Engine/AnalysisEngine.swift:344-345`
- Requirement refs: TDS-215, TDS-216
- Problem: Two related staleness issues introduced by the M6 refactor:
  1. The `pairConfidences: [PairConfidence] = []` parameter on `buildDuplicateGroups` (line 413) is no longer referenced anywhere inside the function body. The caller at the Stage-2 site computes `confidences.map(\.closeness).max() ?? 0.0` before the call and passes it as `maxPairCloseness`; the `pairConfidences` array itself is no longer consumed inside the function. Swift will emit an "immutable value 'pairConfidences' was never used" warning for this parameter.
  2. The comment at lines 344-345 reads "pairConfidences defaults to [] → maxCloseness = 0 → .nearDuplicate (CF-001)". After the fix, the non-Stage-2 path passes `maxPairCloseness: dHashClusterCloseness` (0.875), not 0.0. The comment's reasoning ("maxCloseness = 0") is stale and misleading.
- Why it matters: The unused parameter and stale comment will confuse future maintainers and produce a compiler warning that may be treated as noise or mask real warnings. Neither impacts correctness.
- Required fix (deferred): In a subsequent milestone, either (a) remove `pairConfidences` from the `buildDuplicateGroups` signature if no plan calls for re-internalizing closeness computation, or (b) add a `_ =` suppress and a comment explaining it is retained for API continuity. Update line 344-345 to reflect the actual `dHashClusterCloseness` floor reasoning.
- Verification needed: Confirm the Swift build produces no warnings about `pairConfidences` being unused (the current build succeeds, but the test run summary did not report warning counts). If warnings are present, treat the fix as must-do before the next milestone.

---

## Positives

- **Correct two-signal separation (TDS-009, TDS-215, TDS-216):** `confidenceBucket` and `groupSimilarityConfidence` are computed independently and govern distinct outputs. `confidenceBucket` feeds `KeepRecommendation.confidenceBucket` for UI labeling only. `groupSimilarityConfidence` gates `keepID` and `preCheckedIDs`. The separation is enforced in comments and enforced structurally.

- **Arithmetic verified:** `dHashClusterCloseness = 1.0 - Double(Thresholds.hammingThreshold) / 64.0 = 0.875`. This is above `confidenceBucketMediumMin` (0.82) and below `confidenceBucketHighMin` (0.92), correctly mapping to `.medium`. It is below `exactDuplicateMin` (0.985), so dHash-only groups are typed `.nearDuplicate`, consistent with pre-M6 behavior. The constant derives from `Thresholds.hammingThreshold` so it tracks threshold changes automatically — no magic numbers.

- **All three call sites correctly updated (TDS-216):**
  - Mid-ingest progressive emit: passes `maxPairCloseness: dHashClusterCloseness` (dHash-only path, no Vision yet).
  - Stage-2 Vision path: passes `maxPairCloseness: confidences.map(\.closeness).max() ?? 0.0` (real Vision closeness).
  - dHash-only final pass: passes `maxPairCloseness: dHashClusterCloseness`.

- **REQ-086 guard preserved:** `groupSimilarityConfidence == .neutral` (closeness < 0.70) → `keepID = nil`, `preCheckedIDs = []`. This path is architecturally unreachable via normal scan paths (dHash floor is 0.875; surviving Stage-2 pairs have closeness ≥ 0.78 ≥ 0.70), but the guard is present and exercised by the unit test.

- **Deterministic tiebreak added (TDS-191):** When `QualityScore.bestShot` returns nil (all scores equal), the fallback sorts by `byteSize` desc → `creationDate` desc → `id` asc. This is deterministic and documented.

- **`groupConfidence` now reflects similarity (TDS-215, TDS-038):** Changed from `topScore` (quality proxy) to `maxPairCloseness` (similarity closeness). Confirmed: `groupConfidence` is only passed through in `ReviewViewModel.swift` as a structural field; no downstream code treats it as a quality score in any deletion, paywall, or ranking decision.

- **Safety constraints preserved:** No changes to deletion orchestration, paywall timing, share extension, permissions, `Thresholds.swift`, or `thresholds-v1.json`. `junkGroup(...)` all-checked semantics are unchanged. `ConfidenceBucket.from(margin:)` is unchanged in meaning and implementation.

- **Tests correctly encode fixed behavior:**
  - `testNeutralGroupHasNoPreCheckedIDs`: now asserts `suggestedKeepID != nil` and non-keeps pre-checked for a 2-member burst cluster with flat images (equal quality). Correct.
  - `testNeutralGroupWithNilKeepNeverPreChecksAll`: now asserts `suggestedKeepID != nil` and `preCheckedIDs.count == N-1` for a 3-member burst cluster. Correct.
  - `testLowConfidenceGroupHasNoPreCheckedIDs`: now asserts preselection IS enabled for a dHash-formed group (gradient vs flat). Correct post-M6.
  - `testLowSimilarityConfidenceGroupIsNeutral`: unit tests `ConfidenceBucket.from(closeness:)` boundaries (0.0 → neutral, 0.69 → neutral, 0.70 → low, 0.82 → medium, 0.92 → high) and verifies `dHashClusterCloseness` maps to at least `.medium`. Correct.
  - `testEngineEmitsNeutralRecommendationWhenScoresAreClose` in ExplanationTagTests: preserves `confidenceBucket == .neutral` assertion (ranking label unchanged for equal-quality assets) and changes `XCTAssertNil` to `XCTAssertNotNil` for `keepAssetID`. Correct.

- **Build and test suite:** `xcodebuild build` and `xcodebuild test` both succeeded. All 6 `ConfidencePreselectionTests`, `ExplanationTagTests`, `GroupTypeClassificationTests`, `KeepOverrideTests`, and `AnalysisEngineTests` passed with no failures.

---

## Residual risks

- **`pairConfidences` unused parameter (Finding 1):** Swift may emit a compiler warning. The parameter was intentionally retained to keep the call-site API backward-compatible (the Stage-2 call site still passes `pairConfidences: confidences` for traceability), but the function body does not use it. This is acceptable for this milestone but should be resolved in a follow-up to avoid warning noise masking real issues.

- **`testLowConfidenceGroupHasNoPreCheckedIDs` is now a behavior-change verification, not a guard:** The test now asserts preselection IS enabled (correct post-M6 behavior), but the test name says "HasNoPreCheckedIDs" which is misleading. This does not affect correctness or coverage but may confuse future readers. Renaming is deferred per the plan's instruction to not delete tests in this milestone.

- **Mid-ingest progressive results may show a different keep than the final Vision-refined result (ADR-M4-001, Risk 4 in plan):** This pre-existing limitation is unchanged by M6. Mid-ingest clusters use `dHashClusterCloseness` and the final result is authoritative. The limitation is documented in code comments.

- **REQ-086 neutral guard is architecturally unreachable in normal paths:** The guard exists and is tested via `ConfidenceBucket.from(closeness:)` unit tests, but no integration-level scan path can currently produce a surviving group with closeness < 0.70 (the dHash floor is 0.875; Stage-2 drops pairs below `weakPairRejectBelow` = 0.78 before group formation). The guard is belt-and-suspenders; this is acceptable per the plan's rationale.

---

## Decision

- Outcome: **approved_with_minor_notes**
- Next action: **milestone_done**
- Notes: Finding 1 (unused `pairConfidences` parameter + stale comment) is low severity and deferred. No material correctness, safety, or spec-compliance issues remain. All completion criteria from the plan (§11) are satisfied. The orchestrator may mark M6 done and transition to the next milestone.
