# Milestone M2 Review Feedback

## Metadata

- **Milestone ID:** M2
- **Iteration:** 1
- **Reviewer:** review-agent
- **Date:** 2026-06-21
- **Reviewed artifacts:**
  - `workflow/milestone-M2.plan.md`
  - `workflow/milestone-M2.implementation.md`
  - `App/Models/ExplanationTag.swift`
  - `App/Models/KeepRecommendation.swift`
  - `App/Models/GroupType.swift`
  - `DedupEngine/Sources/DedupEngine/Thresholds.swift`
  - `App/Models/ReviewGroup.swift`
  - `App/ViewModels/ReviewViewModel.swift`
  - `App/ViewModels/ScanViewModel.swift`
  - `App/Engine/AnalysisEngine.swift`
  - `App/Support/AppConfig.swift`
  - `App/Views/GroupReviewView.swift`
  - `App/Views/ScanFlowView.swift`
  - `DECISIONS.md`
  - All new test files under `Tests/ReclaimTests/` and `DedupEngine/Tests/DedupEngineTests/`
  - `config/thresholds-v1.json`
  - Test results: DedupEngine 57 tests / 0 failures; Reclaim 129 tests / 0 failures
- **Outcome:** `approved_with_minor_notes`

---

## Summary

The M2 implementation delivers all eight selected tasks and all tests pass. The core pipeline additions — similarity scoring, neutral-fallback ranking, explanation tags, `KeepRecommendation`, `GroupType`, large-group UX, keep-override, and progressive streaming — are structurally sound. Safety-critical contracts are honored: `ReviewGroup.members` is immutable after formation (TDS-009, TDS-197), keep-at-least-one is enforced atomically in `setKeep`, trust copy stays within the four approved confidence-bucket labels (REQ-086), threshold values mirror `config/thresholds-v1.json` with divergences resolved by ADR-M2-003, and `onClusterFinalized` fires only after cluster membership is final (TDS-199). Three issues are noted that do not block approval: (1) `GroupType` classification is hardcoded to `.nearDuplicate` regardless of feature-print closeness, meaning the `exactDuplicate` case is defined but never emitted; (2) the `"Keep this"` button condition in `GroupReviewView` contains a double-negation that makes the logic harder to reason about than necessary; (3) `confidenceBucketHighMin`, `confidenceBucketMediumMin`, and `confidenceBucketLowMin` are defined in `Thresholds.swift` but are unused dead code because `ConfidenceBucket.from(margin:)` uses ranking-margin thresholds instead. None of these issues introduce incorrect data deletion behavior or trust violations, so they are classified below as medium and low respectively, with remediation deferred to a follow-on commit or M3.

---

## Findings

### Finding 1

- **Severity:** medium
- **Type:** correctness / spec-drift
- **Files:** `App/Engine/AnalysisEngine.swift:252`
- **Requirement refs:** `REQ-041`, `TDS-037`, `TDS-069`, `TDS-070`, `TDS-071`
- **Problem:** The `groupType` assignment in `buildDuplicateGroups` is `featurePrinter != nil ? .nearDuplicate : .nearDuplicate`, which evaluates to `.nearDuplicate` unconditionally. The ternary branches are identical; `.exactDuplicate` is never returned. The `GroupType.exactDuplicate` case exists and is exposed in `ReviewGroup.groupType`, but no group can ever carry it based on the current implementation.
- **Why it matters:** TDS-069–TDS-071 require separate exact-duplicate and near-duplicate scoring paths. The plan specifies that pairs at or above `Thresholds.exactDuplicateMin` must be classified `.exactDuplicate`. The current code always produces `.nearDuplicate`, meaning the UI confidence label and group tags will never reflect exact-duplicate status, and the distinction (which affects user trust language) is never communicated. This is a spec-coverage gap for REQ-041 (near-duplicate vs. exact distinction). It does not affect deletion safety — both types are handled identically downstream — but the classification contract is unfulfilled.
- **Required fix:** Pass the per-pair `PairConfidence` records from `splitByFeaturePrint` up to `buildDuplicateGroups` (they are already computed and returned but the second return value is discarded with `_` at the call site). Use the majority or maximum closeness among intra-cluster confirmed pairs to derive the `GroupType`: if `closeness >= Thresholds.exactDuplicateMin` for the highest-confidence pair, emit `.exactDuplicate`; otherwise emit `.nearDuplicate`. Alternatively, add a separate `groupType` computation path that uses the average or maximum pair closeness recorded during Stage-2 to classify the group after splitting.
- **Verification needed:** Add a unit test in `SimilarityThresholdTests` or a new `GroupTypeClassificationTests` file that: (a) feeds two stub assets with a stub `FeaturePrinting` that returns a distance below `1.0 - Thresholds.exactDuplicateMin`, and verifies the resulting group carries `.exactDuplicate`; (b) feeds a pair with distance above that threshold and verifies `.nearDuplicate`.

---

### Finding 2

- **Severity:** low
- **Type:** correctness / maintainability
- **Files:** `App/Views/GroupReviewView.swift:214–216`
- **Requirement refs:** `REQ-124`, `TDS-197`, `TDS-091`
- **Problem:** The "Keep this" button visibility condition reads:

  ```swift
  if group.category.suggestsKeep && !isKept == false {
      EmptyView()
  } else if group.category.suggestsKeep && marked {
      Button { ... }
  }
  ```

  The first branch evaluates `(!isKept) == false`, which is equivalent to `isKept == true`. When a photo is already kept (`isKept == true`), the first branch is entered and renders `EmptyView()`. When a photo is marked for deletion (`marked == true`, `isKept == false`), the first branch is false, the second is evaluated, and the button is rendered. The logic is functionally correct for the base case, but the first branch is a confusing no-op that makes the intent opaque and is likely an editing artifact. It also means the button is shown any time `marked == true`, even on photos in junk groups — however the second guard `group.category.suggestsKeep` prevents the button from appearing there. The combination still works, but the operator precedence of `!isKept == false` is non-obvious and could mislead a future maintainer into misreading it as `!(isKept == false)`.
- **Why it matters:** This is a maintainability concern. A future change to the condition could silently break the "Keep this" affordance by removing the wrong branch. The spec (REQ-124, TDS-091) requires the affordance to be visible on non-kept members and absent on already-kept members; the current code achieves this but in a fragile way.
- **Required fix:** Collapse the two branches into a single explicit condition:

  ```swift
  if group.category.suggestsKeep && marked {
      Button { reviewVM.setKeep(asset.id, in: group) } label: { ... }
  }
  ```

  The `EmptyView()` branch can be removed entirely; `EmptyView()` is the default when no view is returned from a `@ViewBuilder` block.
- **Verification needed:** Existing `KeepOverrideTests` already cover the view model behavior. A snapshot or UI test verifying the button appears only on marked cells would be ideal but is not strictly required for this fix.

---

### Finding 3

- **Severity:** low
- **Type:** architecture / dead-code
- **Files:** `DedupEngine/Sources/DedupEngine/Thresholds.swift:94–102`
- **Requirement refs:** `TDS-100`, `TDS-101`, `TDS-043`
- **Problem:** `Thresholds.confidenceBucketHighMin` (0.92), `Thresholds.confidenceBucketMediumMin` (0.82), and `Thresholds.confidenceBucketLowMin` (0.70) are defined as public constants mirroring `thresholds-v1.json → ui_confidence_buckets`, but are referenced nowhere in the codebase. `ConfidenceBucket.from(margin:)` uses `neutralIfMarginBelow` and `confidentWinnerMargin` (ranking-margin thresholds) to derive the bucket, which is correct — ranking margin and feature-print closeness serve different roles. The `confidenceBucketXxxMin` constants therefore represent a misalignment: they mirror the JSON's `ui_confidence_buckets.*.min` closeness thresholds (which govern display labeling of similarity groups, not ranking margin classification), but they are unused, so their purpose in code is unclear.
- **Why it matters:** Dead public constants in `Thresholds` could confuse future developers who may try to use them in `ConfidenceBucket.from(margin:)` by mistake, creating a mixed-signal classification. They also imply a spec coverage that does not exist — `SimilarityThresholdTests` does not verify them, so their values are not regression-tested.
- **Required fix:** Either (a) add a doc comment to each constant clarifying that they govern display-label cutoffs for feature-print closeness (not ranking margin) and add tests asserting their values match the JSON; or (b) remove them if they have no planned use and re-introduce them when the display path actually uses them. Option (a) is preferred because the JSON specifies them and TDS-100 requires all thresholds to be single-sourced.
- **Verification needed:** If option (a), add assertions in `SimilarityThresholdTests` for these three constants (following the existing pattern for other constants in that file).

---

## Positives

- **Safety-critical invariants are solid.** `setKeep` and `keepAll` in `ReviewViewModel` only mutate `markedForDeletion`; `ReviewGroup.members` is a `let` and is never reassigned through these operations. The test coverage in `KeepOverrideTests` is thorough: basic override, no-op on nonexistent ID, no-op on junk groups, idempotency, atomicity, and live-totals update.

- **Neutral fallback is correctly implemented.** `ConfidenceBucket.from(margin:)` gates on `Thresholds.neutralIfMarginBelow` and `Thresholds.confidentWinnerMargin` with no magic numbers, and the neutral path sets `keepID = nil` before populating `KeepRecommendation`, satisfying TDS-083, TDS-150, and REQ-086. The `ExplanationTagTests.testEngineEmitsNeutralRecommendationWhenScoresAreClose` test verifies the full path end-to-end.

- **Trust copy is correct.** Every piece of user-visible confidence copy passes through `ConfidenceBucket.label`, which is constrained to the four approved strings: `"High confidence"`, `"Likely"`, `"Possible"`, `"Review manually"`. No view constructs ad-hoc confidence strings. `ExplanationTagTests.testNoSafeToDeleteLanguageInBucketLabels` and `testNoSafeToDeleteLanguageInExplanationTags` enforce the REQ-086 constraint programmatically.

- **TDS-199 respected.** `onClusterFinalized` is fired inside the cluster loop only after `buildDuplicateGroups` returns — after membership is fully locked. The callback never fires mid-formation. `ProgressiveScanTests.testEmittedGroupMembersDoNotChangeAfterEmission` verifies this contract.

- **Threshold alignment is complete and tested.** `SimilarityThresholdTests` asserts every constant in `Thresholds.swift` against the expected JSON values, including ordering invariants. The ADR-M2-003 decision record is correct — `timeWindow` was changed from 60 s to 120 s to match the JSON, and the `ClusteringTests` boundary test was updated to use `Thresholds.timeWindow + 1` to avoid re-introducing a magic number.

- **TDS-009 (grouping independent of ranking) is enforced architecturally.** Group membership is locked before `buildDuplicateGroups` is called; the ranking margin and explanation-tag derivation occur entirely within that function without any possibility of altering the `members` array passed in. `KeepOverrideTests.testSetKeepDoesNotModifyGroupMembership` verifies this at the view-model layer.

- **`PresentationConfig.largeGroupCollapseThreshold` is named, config-referenced, and tested.** The constant is used in `ReviewGroup.isLargeGroup` and `ReviewViewModel.init` with a direct citation of `DECISIONS.md`. `LargeGroupUXTests.testCollapseThresholdIsNamedConstant` asserts its value and positive-ness.

- **ADR coverage is complete.** DECISIONS.md contains ADR-M2-001 (large-group collapse + keep-all), ADR-M2-002 (performance targets and tuning constant governance), and ADR-M2-003 (timeWindow change). All three are required by TASK-X-004; all three are present with substantive rationale.

- **Streaming rate-limiting is correctly implemented.** `ScanViewModel.handleClusterFinalized` uses `Date()` and `minEmitIntervalMs` from `StreamingConfig` to rate-limit UI updates, and the guard condition uses `lastEmitDate == .distantPast` to allow the first emission through unconditionally. No magic numbers are present.

- **Performance baseline test is appropriately scoped.** `PerformanceBaselineTests` uses a 50 s CI budget (10x the 5 s release target) as documented in ADR-M2-002, and includes separate constant-guard tests for `analysisBatchSize` and `thumbnailMaxDimension` to prevent silent regressions.

---

## Residual Risks

1. **`GroupType.exactDuplicate` is never emitted (Finding 1).** Until the fix is applied, the UI will always show `.nearDuplicate` labels, which understates certainty for pixel-identical images. This does not affect deletion safety but reduces UI accuracy. Severity is medium; acceptable to carry into M3 if M2 closure is time-constrained, but the fix is straightforward.

2. **Group confidence uses quality score as proxy.** `groupConfidence` is set to `topScore` (the highest per-asset quality score) rather than a feature-print pair closeness. This is acknowledged in the code comment and is an acceptable placeholder for M2 because `groupConfidence` is not yet used to gate any behavior. It should be revisited when Stage-2 feature-print closeness data is available (likely M3).

3. **`onClusterFinalized` fires at batch completion, not per-cluster within a batch.** The implementation handoff correctly documents this. TDS-199 (never fire for a partial cluster) is satisfied because the entire batch is processed before the callback fires. However, with `analysisBatchSize = 200`, this means a library section with 200 assets in one batch will not emit any streaming results until the entire batch finishes. The progressive-emission value degrades on dense, same-day libraries. This is acceptable for M2 but is a known coarseness acknowledged in the handoff.

4. **Physical device performance not validated.** `PerformanceBaselineTests` uses stub thumbnails. The 5 s / 1,000 assets release target documented in ADR-M2-002 cannot be confirmed without a real Vision + PhotoKit run on an iPhone 12. This is an accepted limitation for M2 (documented in the handoff and in DECISIONS.md). Physical profiling should be completed before M3 is closed.

5. **`confidenceBucketHighMin/MediumMin/LowMin` are dead code (Finding 3).** These constants are unused and untested. Their presence creates a latent risk of misuse. Acceptable to carry as low-severity but should be resolved in M3.

---

## Decision

**`approved_with_minor_notes`**

All eight M2 tasks are implemented and all 186 tests (57 DedupEngine + 129 Reclaim) pass. The three findings above are not material to deletion safety, privacy, threshold governance, or trust copy. Finding 1 (GroupType always nearDuplicate) is the most substantive: it represents an incomplete implementation of TDS-071 but does not cause incorrect deletion behavior or violate any user-safety contract. It is classified medium and should be remediated in a follow-on commit before M3 review, but it does not block M2 approval.

**Next action:** `milestone_done` — the orchestrator may mark M2 done in `workflow/state.json` and update `TASKS.md` task statuses to `[x]` for TASK-M2-001, TASK-M2-002, TASK-M2-004, TASK-M2-005, TASK-M2-007, TASK-M2-008, TASK-M2-009, and TASK-M2-010. The three findings above should be carried as tracked items into M3 remediation rather than blocking M2 close.
