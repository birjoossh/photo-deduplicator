# Milestone M3 — Review Feedback

## Metadata

| Field | Value |
|---|---|
| Milestone ID | M3 |
| Iteration | 1 of 3 |
| Reviewer | review-agent |
| Review Date | 2026-06-22 |
| Test Status | 143 tests, 0 failures — BUILD SUCCEEDED / TEST SUCCEEDED |
| DedupEngine Status | 57 tests, 0 failures |

---

## Summary

This is the iteration-1 follow-up review after remediation of two findings from iteration 0.

Both FINDING-001 (medium: per-subcluster confidence contamination) and FINDING-002 (low: `deleteCanceled` dismiss path not wired) have been correctly resolved. The implementations match exactly what the required-fix sections specified, and the new test exercises the precise scenario that exposed the original defect.

No new issues were introduced by the remediation. The M3 milestone is complete and meets its acceptance bar.

---

## Findings

### FINDING-001 — RESOLVED

| Field | Value |
|---|---|
| Severity | medium |
| Status | RESOLVED |
| Files | `App/Engine/AnalysisEngine.swift` lines 170–176 |
| Requirement refs | REQ-041; TDS-037, TDS-069, TDS-071; M3 plan Risk 1 mitigation |

**Verification:** The Stage-2 subcluster-appending loop at lines 170–176 of `AnalysisEngine.swift` now correctly filters `clusterConfidences` to only pairs where both `assetAID` and `assetBID` are members of the current subcluster, using `Set(subcluster)` containment checks on both fields before passing `scopedConfidences` to `buildDuplicateGroups`. The `PairConfidence` field names used (`assetAID`, `assetBID`) match the struct definition at lines 37–38. The fix is identical to the required-fix code block specified in iteration 0.

**New test — verified:** `testNearDuplicateSubclusterNotContaminatedByExactDuplicateSibling` in `Tests/ReclaimTests/GroupTypeClassificationTests.swift` uses four assets with identical dHash (all `Fixtures.gradient()`) producing a single Stage-1 cluster, then `PairDistanceMapFeaturePrinter` assigns distance 0.0 to the `a:b` pair (closeness 1.0, exactDuplicate), distance 0.05 to `c:d` (closeness 0.95, nearDuplicate), and distance 1.0 to all four cross-pairs (below `clusterLinkMin`, not linked). The test asserts that two groups are emitted, subcluster-A is `.exactDuplicate`, and subcluster-B is `.nearDuplicate`. This directly exercises the contamination scenario from FINDING-001.

**`PairDistanceMapFeaturePrinter` — verified:** Added to `Tests/ReclaimTests/Support/TestSupport.swift` lines 99–110. The key is formed by `[a, b].sorted().joined(separator: ":")` which matches the `splitByFeaturePrint` call order (`cluster[i]`, `cluster[j]` where `i < j`). The test map uses the same sort convention (e.g., `"a:b"`, `"a:c"`, `"b:c"`). The double-check: the loop in `splitByFeaturePrint` iterates `i` from 0 to count-1 and `j` from `i+1` to count-1, so the first argument is always lexicographically earlier given the fixture asset IDs `["a", "b", "c", "d"]` which are already sorted — the sorted-join and the loop order agree.

---

### FINDING-002 — RESOLVED

| Field | Value |
|---|---|
| Severity | low |
| Status | RESOLVED |
| Files | `App/Views/DeleteSummaryView.swift` lines 75–82 |
| Requirement refs | REQ-036; TDS-135 |

**Verification:** `DeleteSummaryView.body` now has an `.onDisappear` modifier at lines 75–82 that calls `reviewVM.cancelDelete()` guarded by `if reviewVM.lastDeleteOutcome != .completed`. The `lastDeleteOutcome` property is `DeleteOutcome?` (line 14 of `ReviewViewModel.swift`), making the comparison type-safe. The guard correctly distinguishes the success path (where `.onChange` already calls `dismiss()` and sets `lastDeleteOutcome` to `.completed`) from the cancel / swipe-down path. This satisfies TDS-135 and the REQ-036 metric contract.

---

## Positives

All positives from iteration 0 remain valid and are not repeated here in detail. The following additionally apply to the remediation:

**Per-subcluster filtering is structurally sound.** The `Set(subcluster)` construction is O(n) per subcluster and the filter is O(k) where k is the total pair count. For typical burst-shot clusters (2–10 assets), this is negligible. The fix introduces no new allocations in the hot non-Stage-2 path.

**The test covers the exact defect scenario.** The four-asset, two-subcluster design with cross-pair distances of 1.0 (below `clusterLinkMin` 0.88) guarantees the union-find produces exactly two disjoint components. The test does not rely on undocumented threshold values — it cites `exactDuplicateMin` (0.985) and `clusterLinkMin` (0.88) inline.

**`PairDistanceMapFeaturePrinter` is a clean test double.** It adds no production-code surface, uses the same sorted-key convention as the test distance map, and is correctly scoped to `TestSupport.swift`. It complements `FixedDistanceFeaturePrinter` (uniform distance for all pairs) and `StubFeaturePrinter` (visual-class-based) without replacing either.

**`onDisappear` guard is idiomatic SwiftUI.** The success path sets `lastDeleteOutcome = .completed` before the `dismiss()` call inside `onChange`, so the `onDisappear` guard correctly fires only for non-confirmed dismissals.

**Test count increase is exactly one.** 143 - 142 = 1, matching exactly the one new test added for FINDING-001. No unrelated tests were added or removed.

---

## Residual Risks

**R3 — `testConsumeClears` verifies bridge-level, not AppModel state reset (unchanged from iteration 0):** Correct behavior; no fix required. Documented as v1 known limitation.

**R4 — Production analytics sink is a no-op (unchanged from iteration 0):** Explicitly accepted in ADR-M3-002; no vendor selected pre-v1.

Both R1 and R2 from iteration 0 are resolved. No new residual risks were introduced by the remediation.

---

## Decision

`approved`

**Rationale:** Both material findings from iteration 0 are correctly resolved. FINDING-001's fix matches the required code exactly and is covered by a new test that exercises the precise multi-subcluster contamination scenario. FINDING-002's fix is idiomatic, type-safe, and correctly guarded against the success path. The build passes (143 tests, 0 failures). No new issues were introduced. All previously noted positives and the non-material residual risks R3 and R4 remain valid. The M3 milestone meets its bounded acceptance bar.

**next_action:** `handoff_to_orchestrator`

---

## TDS-165 through TDS-191 Evidence Notes (TASK-M3-007)

Unchanged from iteration 0 — all 27 items satisfied. Reproduced for completeness.

| TDS | Evidence | Status |
|---|---|---|
| TDS-165 | Full traceability matrix maps every M3 task to PRD requirements; M3 Task Attribution Index added | Satisfied |
| TDS-166 | Matrix Owner column lists primary module for every PRD item | Satisfied |
| TDS-167 | Matrix Verification column lists test name or verification style for each acceptance criterion | Satisfied |
| TDS-168 | CF-001 threshold (`exactDuplicateMin = 0.985`) sourced from `config/thresholds-v1.json`; `GroupTypeClassificationTests` provide regression coverage | Satisfied |
| TDS-169 | `PhotoAuthStatus` denied/limited -> `PermissionView`; `reviewVM.deleteError` -> error label in `DeleteSummaryView`; `scanFailed` event covers engine-level failures | Satisfied |
| TDS-170 | `full-traceability-matrix.md` maintained and updated with M3 Task Attribution Index | Satisfied |
| TDS-171 | M1 complete — `AuthorizationStateTests` | Satisfied (prior milestone) |
| TDS-172 | M1 complete — `BucketingTests` | Satisfied (prior milestone) |
| TDS-173 | M1 complete — `ExplanationTagTests` | Satisfied (prior milestone) |
| TDS-174 | M1 complete — `ReviewSelectionTests` | Satisfied (prior milestone) |
| TDS-175 | M2 complete — `AnalysisEngineTests` | Satisfied (prior milestone) |
| TDS-176 | M2 complete — `AnalysisEngineTests` | Satisfied (prior milestone) |
| TDS-177 | M2 complete — `ExplanationTagTests` | Satisfied (prior milestone) |
| TDS-178 | M2 complete — `ReviewSelectionTests` | Satisfied (prior milestone) |
| TDS-179 | M3 complete (TASK-M3-001) — `EntitlementsGatingTests` | Satisfied |
| TDS-180 | M3 complete (TASK-M3-002) — `EntitlementsGatingTests` | Satisfied |
| TDS-181 | TASK-M3-004 — `ShareExtensionIntegrationTests.swift` (4 tests passing) | Satisfied |
| TDS-182 | TASK-M3-005 — `ObservabilityLogger.swift` exists, 12 events, 6 dimensions, `ObservabilityTests.swift` (5 tests passing) | Satisfied |
| TDS-183 | Grep of `URLSession` in `App/` and `ShareExtension/` returns zero hits; observability logger is a no-op; no data transmitted | Satisfied |
| TDS-184 | Deletion requires explicit user tap on "Delete N Photos" button in `DeleteSummaryView`, followed by iOS system confirmation dialog — no auto-delete path exists | Satisfied |
| TDS-185 | No `BGTask`, `BackgroundTask`, or background execution modes; grep confirms zero background-mode references in production code | Satisfied |
| TDS-186 | App scope is scan + delete only; no album creation, rename, move, or gallery browsing features exist in any view or view model | Satisfied |
| TDS-187 | `AnalysisEngine` (grouping), `QualityScore`/`KeepRecommendation` (ranking), `ReviewViewModel.confirmDelete` (deletion), `Store` (monetization) are separate types with no entanglement | Satisfied |
| TDS-188 | `config/thresholds-v1.json` exists as the named versioned artifact; `Thresholds.swift` loads it; no threshold modified in M3 (TASK-X-002 by attestation, ADR-M3-001) | Satisfied |
| TDS-189 | `PhotoAuthStatus` denied/limited states handled by `PermissionView` with explicit messaging; `deleteError` handled by `Text(error)` label in `DeleteSummaryView` | Satisfied |
| TDS-190 | `ShareExtensionIntegrationTests.swift` is a dedicated file separate from `ScopeIsolationTests.swift`; both exist and all tests pass | Satisfied |
| TDS-191 | Ranking (`QualityScore`, `KeepRecommendation`), grouping (`AnalysisEngine.buildDuplicateGroups`), deletion (`ReviewViewModel.confirmDelete`), and monetization (`Store`) are separate types and functions with defined boundaries | Satisfied |
