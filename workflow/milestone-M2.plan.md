# Milestone M2 Plan

**Milestone:** M2  
**Status:** PLAN  
**Date:** 2026-06-21  
**Produced by:** planner-agent

---

## Scope and Goal

Milestone 2 completes the similarity analysis pipeline and the review UX contracts that depend on it. When M2 is done the app can produce reviewable duplicate/near-duplicate groups with keep recommendations, explain those recommendations in plain UI copy, handle large groups gracefully, emit results progressively during analysis, allow the user to override the suggested keep at the summary stage, and meet documented device-performance baselines.

The two already-done tasks (TASK-M2-003 stable group formation; TASK-M2-006 delete-summary view model) provide the foundation M2 tasks build on. They are not re-implemented.

---

## Selected Tasks and Requirement Coverage

### TASK-M2-001 — Deterministic candidate generation using config-backed heuristics
- **Requirements:** `REQ-064` (duplicate/near-duplicate detection in MVP), `REQ-117` (thresholds defined well enough that no behavior is invented)
- **TDS:** `TDS-064` (candidate generation input/output contract), `TDS-065` (bounded candidate pair set), `TDS-066` (cheap heuristics first), `TDS-067` (no all-pairs comparison on large buckets), `TDS-068` (deterministic for fixed input + config), `TDS-100` (all thresholds in one config surface), `TDS-101` (threshold config versioned), `TDS-102` (threshold changes are behavior changes), `TDS-103` (no magic numbers in feature code), `TDS-175` (M2 delivery marker: candidate generation + similarity scoring)
- **What it does:** The engine's Stage-3 candidate generation must restrict the candidate pair set using temporal locality (`time_window_seconds`), burst relationships, and lightweight fingerprints (`prefilter_similarity_min`), bounded by `max_candidate_pairs_per_asset`. All four parameters must come from `config/thresholds-v1.json` → `candidate_generation`, not from inline constants. The sliding-window approach already present in `DedupEngine/Sources/DedupEngine/Clustering.swift` satisfies the O(n) determinism requirement but currently reads from `DedupEngine/Sources/DedupEngine/Thresholds.swift` which has independent hard-coded values. These must be reconciled: the canonical values live in `config/thresholds-v1.json` and `Thresholds.swift` must mirror them (or be replaced by a config-loading path). Any deviation between the JSON and the Swift constants is a bug.

### TASK-M2-002 — Similarity scoring with versioned thresholds
- **Requirements:** `REQ-041` (find near-duplicates beyond Apple), `REQ-064` (duplicate/near-duplicate detection in MVP)
- **TDS:** `TDS-069` (scored pairs with pair confidence output), `TDS-070` (per-pair confidence output), `TDS-071` (separate exact-duplicate and near-duplicate scoring paths), `TDS-072` (per-method scores recorded for debug/tuning), `TDS-073` (thresholds versioned and testable), `TDS-188` (threshold config exists as a named versioned artifact)
- **What it does:** The AnalysisEngine's Stage-2 vision confirmation produces a feature-print distance but does not yet classify pairs as `exact_duplicate` vs `near_duplicate` using the `similarity` section of `thresholds-v1.json`. This task introduces explicit scoring paths: pairs below `exact_duplicate_min` hamming distance (or above feature-print closeness equivalent) are classified exact; pairs that clear `near_duplicate_min` but not exact are classified near; pairs below `weak_pair_reject_below` are dropped before grouping; `cluster_link_min` governs which pairs can link cluster members. Per-method scores (dHash distance, feature-print distance) must be preserved on the `CandidatePair` equivalent data structure for future tuning. The `SimilarityGroup.groupType` and `groupConfidence` fields (TDS-037, TDS-038) must be populated using these thresholds.

### TASK-M2-004 — Best-shot ranking with neutral fallback
- **Requirements:** `REQ-025` (help choose the best photo), `REQ-043` (best-shot suggestion with full manual override), `REQ-080` (each group has an explicit keep recommendation or intentional neutral state), `REQ-104` (false positives are a major trust risk)
- **TDS:** `TDS-079` (ranking input/output contract), `TDS-080` (output is a `KeepRecommendation`), `TDS-081` (ranking independent from group membership), `TDS-082` (quality signals where defensible), `TDS-083` (neutral recommendation when no clear winner), `TDS-150` (ranking neutrality when confidence is weak), `TDS-177` (M2 delivery marker: best-shot recommendation)
- **What it does:** `QualityScore` in `DedupEngine/Sources/DedupEngine/QualityScore.swift` already scores sharpness and resolution. The `AnalysisEngine` already calls `QualityScore.bestShot` and sets `suggestedKeepID`. What is missing is the neutral fallback governed by thresholds from `thresholds-v1.json` → `ranking`: if the quality score margin between the top candidate and the second candidate is below `neutral_if_margin_below`, the recommendation must be neutral (`suggestedKeepID = nil`) and the UI must convey this. If the margin exceeds `confident_winner_margin`, the recommendation is `high` confidence. The `KeepRecommendation.confidenceBucket` field (TDS-043) must map to `ui_confidence_buckets` in the config. Ranking must never alter group membership — groups are formed first, ranking runs after (TDS-009, TDS-081). The confidence bucket must be propagated to `ReviewGroup` or a companion struct so the UI can render the appropriate label.

### TASK-M2-005 — Explanation-tag model and review copy support
- **Requirements:** `REQ-089` (explain why a photo is suggested for removal or kept), `REQ-107` (decide whether best-shot suggestions include explanation labels), `REQ-119` (trust language reviewed alongside actual UX)
- **TDS:** `TDS-039` (optional explanation metadata on `SimilarityGroup`), `TDS-044` (optional explanation tags on `KeepRecommendation`), `TDS-124` (each UX state has a minimum UI payload)
- **What it does:** Add an `ExplanationTag` enum (or equivalent named type) with cases covering the reasons a photo is recommended for keeping (e.g., `sharper`, `higherResolution`, `editedVersion`, `mostRecent`) and the reasons a photo is suggested for removal (e.g., `lowerResolution`, `lessSharp`, `olderVersion`). The `KeepRecommendation` struct (TDS-044) must carry an optional `ExplanationTag` collection so the UI can display human-readable rationale. The `ReviewGroup` model (TDS-039) may carry group-level explanation metadata (e.g., `nearDuplicate`, `burstShots`). Trust copy must be moderate — avoid words like "safe to delete" unless confidence is demonstrably high. The `ui_confidence_buckets` labels in `thresholds-v1.json` (`High confidence`, `Likely`, `Possible`, `Review manually`) define the allowed copy vocabulary.

### TASK-M2-007 — Large-group UX defaults (collapsed/expanded; keep-all)
- **Requirements:** `REQ-108` (decide whether large groups default to collapsed or expanded), `REQ-109` (decide whether to support an explicit keep-all affordance at group and bucket level)
- **TDS:** `TDS-089` (review projection input/output), `TDS-091` (UI models support override, explanation, and selection state), `TDS-118` (review-ready UX state)
- **What it does:** Decide and implement the large-group default UX. The decision: groups with more than a threshold number of members (suggest: 5, but make this config-derivable or a named constant — not a magic number) default to collapsed in the review grid. A group can be expanded by tapping. An explicit "Keep All" action must be available at group level for duplicate groups; tapping it marks all members as kept (removes all from `markedForDeletion`) for that group. The `GroupCard` view in `App/Views/GroupReviewView.swift` must support a collapsed/expanded toggle. The `ReviewViewModel` must have a method to apply keep-all for a group without violating keep-at-least-one. ADR or DECISIONS.md entry is required for the collapsed-by-default and keep-all decisions per `TASK-X-004`.

### TASK-M2-008 — Minimum device performance targets and baseline profiling
- **Requirements:** `REQ-106` (large libraries can create slow scan times), `REQ-110` (define minimum device performance target for acceptable scan latency)
- **TDS:** `TDS-105` (bucket browsing should feel immediate), `TDS-106` (scan time per 1,000 assets within release performance target), `TDS-107` (memory safe for host app and share extension), `TDS-108` (large scans support progressive results — now superseded by TDS-198), `TDS-109` (prefer metadata and downsampled reps before high-cost image work), `TDS-110` (cache derived signals), `TDS-111` (incremental scheduling to avoid blocking main thread), `TDS-112` (tune separately for app and share-extension constraints)
- **What it does:** Establish documented, testable performance targets. The minimum targets are:
  - Scan time ≤ 5 seconds per 1,000 image assets on an iPhone 12 or newer (this becomes the release regression baseline).
  - Memory headroom ≥ 50 MB free during a 1,000-asset scan in the main app.
  - Main thread never blocked for more than 16 ms (one frame) by analysis work.
  These targets must appear in `DECISIONS.md` and must be covered by at least one performance-oriented test that fails if the targets are violated. The existing `AnalysisConfig.analysisBatchSize = 200` and `AnalysisConfig.thumbnailMaxDimension = 256` are the primary tuning levers; this task documents why they are set to these values and adds assertions that they are not quietly raised without review.

### TASK-M2-009 — Keep-override at the accept/summary stage within duplicate groups
- **Requirements:** `REQ-124` (at the accept stage the user can override which photo is kept; deletion set updates; keep-at-least-one preserved)
- **TDS:** `TDS-197` (DeletionPlan re-derives when keep choice changes; grouping unchanged when only keep choice changes), `TDS-091` (UI models support override), `TDS-092` (review projection distinguishes suggestion from final user selection)
- **What it does:** The `ReviewViewModel` already supports toggling individual assets, which lets the user indirectly change the kept photo by un-marking the suggested keep and marking others. However, there is no explicit "Make this the kept photo" affordance, and the `suggestedKeepID` is immutable on `ReviewGroup`. This task adds:
  1. A `setKeep(_ id: String, in group: ReviewGroup)` method on `ReviewViewModel` that atomically sets the given asset as the kept photo (removes from `markedForDeletion`) and marks all other duplicate-group members for deletion, subject to the keep-at-least-one invariant.
  2. UI affordance in `GroupCard` / `PhotoCell` in `GroupReviewView.swift` — a contextual "Keep this" button or long-press action visible on any non-kept photo in a duplicate group at the summary stage.
  3. Grouping must remain unchanged: `ReviewGroup.members` and `group.id` do not change; only `markedForDeletion` changes.
  4. Unit tests verifying the invariant holds when `setKeep` is called.

### TASK-M2-010 — Progressive per-cluster scan results
- **Requirements:** `REQ-125` (groups appear incrementally as clusters finalize; user can begin reviewing before full scope completes; final result set deterministic)
- **TDS:** `TDS-198` (emit reviewable groups incrementally as each cluster/ingest sub-batch finalizes; sub-batch size and emit cadence from `streaming` config section), `TDS-199` (do not show a group before its cluster is finalized; final set deterministic), `TDS-200` (UI presents incremental results with in-progress affordance and stable transition to completed state)
- **What it does:** The current `ScanViewModel.phase` is a simple `.scanning(fraction)` / `.finished(ScanResult)` model with no intermediate partial results. This task replaces or extends the scanning phase to expose partial results as clusters finalize:
  1. Add a `.streaming(partial: ScanResult, fraction: Double)` phase (or equivalent) to `ScanViewModel.Phase`.
  2. Modify `AnalysisEngine.scan` to accept an optional `onClusterFinalized: @Sendable ([ReviewGroup]) -> Void` callback that fires each time a new cluster is complete. The callback fires after the whole cluster's membership is locked (TDS-199); it never fires for a partial cluster.
  3. Sub-batch size comes from `AppConfig`/`AnalysisConfig.analysisBatchSize` (already 200, matching `thresholds-v1.json` → `streaming.ingest_sub_batch_size`); emit cadence is governed by `streaming.min_emit_interval_ms` (150 ms) to avoid UI thrash.
  4. `ScanFlowView` and `ScanFlowInner` must render the partial `ScanResult` while scanning is in progress, with a visible in-progress indicator (progress bar or spinner) so the user knows more results are coming (TDS-200).
  5. The final `ScanResult` when the scan completes must be deterministic for a fixed input set and threshold version (TDS-199).

---

## Touched Files

### Files to be modified

| File | Task(s) | Why |
|---|---|---|
| `DedupEngine/Sources/DedupEngine/Thresholds.swift` | M2-001 | Reconcile hard-coded constants with `thresholds-v1.json`; add `candidateGeneration` and `similarity` threshold mirrors |
| `DedupEngine/Sources/DedupEngine/Clustering.swift` | M2-001 | Thread `max_candidate_pairs_per_asset` and `prefilter_similarity_min` from thresholds; document that all heuristics are config-backed |
| `App/Engine/AnalysisEngine.swift` | M2-001, M2-002, M2-004, M2-010 | Add similarity classification paths (exact/near/weak); attach confidence bucket and explanation tags to groups; add `onClusterFinalized` progressive-emit callback; wire neutral fallback |
| `App/Models/ReviewGroup.swift` | M2-002, M2-004, M2-005, M2-007 | Add `groupType` (exact/near), `groupConfidence`, `explanationTags` fields; add keep-all helper; carry confidence bucket |
| `App/ViewModels/ReviewViewModel.swift` | M2-007, M2-009 | Add `setKeep(_:in:)` method; add `keepAll(in:)` method; add `isExpanded` state for large groups |
| `App/ViewModels/ScanViewModel.swift` | M2-010 | Add `.streaming(partial: ScanResult, fraction: Double)` phase; wire `onClusterFinalized` callback from engine |
| `App/Views/GroupReviewView.swift` | M2-005, M2-007, M2-009 | Add collapsed/expanded group header with toggle; add "Keep All" button; add explanation-tag label under keep badge; add "Keep this" affordance on photo cells |
| `App/Views/ScanFlowView.swift` | M2-010 | Render partial `ScanResult` during `.streaming` phase with in-progress indicator |
| `App/Views/ScanProgressView.swift` | M2-010 | Show partial results inline during streaming rather than blank progress-only screen |
| `App/Support/AppConfig.swift` | M2-001, M2-008 | Add `StreamingConfig` enum constants mirroring `streaming` section; document performance targets |
| `config/thresholds-v1.json` | M2-001, M2-002, M2-004, M2-008 | Confirm all M2-relevant threshold fields are present (they are); may need minor additions for `large_group_collapse_threshold` |
| `DECISIONS.md` | M2-007, M2-008 | Record collapsed-by-default and keep-all UX decisions; record performance baseline decisions |

### New files to create

| File | Task(s) | Why |
|---|---|---|
| `App/Models/ExplanationTag.swift` | M2-005 | Enum with cases for keep reasons and removal reasons; carries human-readable string |
| `App/Models/KeepRecommendation.swift` | M2-004, M2-005 | Struct with `groupID`, `keepAssetID` (optional for neutral), `confidenceBucket`, `explanationTags` |
| `App/Models/GroupType.swift` | M2-002 | Enum `exactDuplicate`, `nearDuplicate` used in `ReviewGroup.groupType` |
| `DedupEngine/Tests/DedupEngineTests/SimilarityThresholdTests.swift` | M2-002 | Verifies that exact/near/weak classification paths use config values |
| `DedupEngine/Tests/DedupEngineTests/RankingNeutralityTests.swift` | M2-004 | Verifies neutral fallback fires when margin < `neutral_if_margin_below` |
| `Tests/ReclaimTests/KeepOverrideTests.swift` | M2-009 | Unit tests for `setKeep` invariants |
| `Tests/ReclaimTests/ProgressiveScanTests.swift` | M2-010 | Verifies partial results arrive before `finished`; verifies final set is deterministic |
| `Tests/ReclaimTests/PerformanceBaselineTests.swift` | M2-008 | `measure {}` block over a synthetic 1,000-asset scan; fails if baseline is exceeded |
| `Tests/ReclaimTests/ExplanationTagTests.swift` | M2-005 | Verifies that explanation tags are populated and trust copy stays within allowed vocabulary |
| `Tests/ReclaimTests/LargeGroupUXTests.swift` | M2-007 | Verifies collapsed default, expansion, and keep-all on `ReviewViewModel` |

---

## Implementation Order

The ordering below minimizes blocked dependencies. Each stage can be implemented incrementally.

### Stage A: Config alignment and scoring foundation (TASK-M2-001, TASK-M2-002)

1. Reconcile `DedupEngine/Sources/DedupEngine/Thresholds.swift` with `config/thresholds-v1.json` → `candidate_generation` and `similarity`. The current `Thresholds.swift` has `hammingThreshold: Int = 10` and `timeWindow: TimeInterval = 60` which correspond to the JSON's `candidate_generation` section. Add `maxCandidatePairsPerAsset` and `prefilterSimilarityMin` constants.
2. Introduce `GroupType` enum and update `ReviewGroup` to carry it.
3. Update `AnalysisEngine.scan` to classify groups as `.exactDuplicate` or `.nearDuplicate` based on threshold comparisons, and drop pairs below `weak_pair_reject_below`. Record per-pair scores.
4. Wire `SimilarityGroup.groupConfidence` through to `ReviewGroup.groupConfidence`.
5. Add `SimilarityThresholdTests` and update `ClusteringTests` to verify config-backing.

**Why first:** Everything downstream (ranking, explanation tags, progressive emit) depends on groups having correct type and confidence fields.

### Stage B: Ranking with neutral fallback and explanation tags (TASK-M2-004, TASK-M2-005)

1. Add `KeepRecommendation` struct and `ExplanationTag` enum.
2. Update `AnalysisEngine` to compute the quality score margin and emit neutral (`suggestedKeepID = nil`, `confidenceBucket = .neutral`) when margin < `neutral_if_margin_below`.
3. Emit an `ExplanationTag` for the winning asset based on which signal dominated (sharpness vs resolution).
4. Propagate `KeepRecommendation` to `ReviewGroup`.
5. Add `GroupReviewView.swift` label under the "Keep" star showing the primary explanation tag.
6. Add `RankingNeutralityTests`, `ExplanationTagTests`, and update `AnalysisEngineTests` to cover neutral state.

**Why second:** Neutral fallback is a safety-critical behavior (avoids falsely directing deletion). Explanation tags are cheap to add here because the score signals are available at ranking time.

### Stage C: Large-group UX defaults and keep-all (TASK-M2-007)

1. Add a `isExpanded: [String: Bool]` dictionary (keyed by group id) to `ReviewViewModel`.
2. Add `keepAll(in: ReviewGroup)` method to `ReviewViewModel`.
3. Update `GroupCard` in `GroupReviewView.swift` to show a collapsed header when `isExpanded[group.id] == false` and the group has more than the collapse threshold members. Add an expand/collapse button.
4. Add "Keep All" button in the group header for duplicate groups.
5. Record the design decisions in `DECISIONS.md`.
6. Add `LargeGroupUXTests`.

**Why third:** Does not depend on progressive emission, can be developed against the existing synchronous scan.

### Stage D: Keep-override affordance at accept stage (TASK-M2-009)

1. Add `setKeep(_ id: String, in group: ReviewGroup)` to `ReviewViewModel`.
2. Add "Keep this" tap/button to `PhotoCell` inside `GroupReviewView.swift`, visible for non-kept duplicate-group members.
3. Add `KeepOverrideTests`.

**Why fourth:** Depends on the updated `ReviewViewModel` structure from Stage C. Does not depend on progressive emission.

### Stage E: Progressive per-cluster scan results (TASK-M2-010)

1. Add `.streaming(partial: ScanResult, fraction: Double)` to `ScanViewModel.Phase`.
2. Add `onClusterFinalized` callback parameter to `AnalysisEngine.scan`.
3. Update `ScanViewModel.start()` to collect emitted clusters incrementally and merge them into a partial `ScanResult`.
4. Update `ScanFlowInner` to render the partial result list while in `.streaming` phase with a progress bar or spinner overlay.
5. Add `ProgressiveScanTests`.

**Why last:** Requires a stable `ScanResult` data model (Stage A), stable group content (Stages B, C), and a stable `ScanViewModel`. Changes to the scan phase affect multiple views, so stability of other view logic is valuable before this change.

### Stage F: Performance baselines (TASK-M2-008)

1. Document performance targets in `DECISIONS.md`.
2. Add `PerformanceBaselineTests` using `measure {}` over a synthetic 1,000-asset scan fixture.
3. Assert `analysisBatchSize` and `thumbnailMaxDimension` are not changed above tuned values without review.

**Why last:** Can be written once the full pipeline is stable. Performance tests fail meaningfully only against a complete implementation.

---

## Deliverables

- `DedupEngine/Sources/DedupEngine/Thresholds.swift` fully aligned with `config/thresholds-v1.json`; no magic numbers in feature code.
- `AnalysisEngine.scan` that classifies exact/near duplicates, drops weak pairs, propagates group confidence, emits neutral ranking when margin is insufficient, and fires progressive cluster callbacks.
- `KeepRecommendation` struct and `ExplanationTag` enum carrying actionable rationale for UI.
- `ReviewGroup` extended with `groupType`, `groupConfidence`, and a `KeepRecommendation`.
- `ReviewViewModel` extended with `setKeep`, `keepAll`, and `isExpanded` state.
- `GroupReviewView` supporting collapsed groups, expand toggle, "Keep All" button, explanation tag label, and "Keep this" override affordance.
- `ScanViewModel` with `.streaming` phase and `ScanFlowView` rendering incremental results.
- Documented performance targets in `DECISIONS.md` backed by a `PerformanceBaselineTests` test.
- An ADR / `DECISIONS.md` entry recording collapsed-by-default and keep-all decisions (TASK-X-004).

---

## Tests

### Unit tests (DedupEngine package)

| Test file | Task | What to verify |
|---|---|---|
| `DedupEngineTests/SimilarityThresholdTests.swift` | M2-001, M2-002 | Exact/near/weak classification uses config values; changing threshold changes classification outcome |
| `DedupEngineTests/RankingNeutralityTests.swift` | M2-004 | When margin < `neutral_if_margin_below`, `bestShot` returns nil or neutral signal |
| `DedupEngineTests/ClusteringTests.swift` (extend) | M2-001 | `max_candidate_pairs_per_asset` caps fanout; `prefilter_similarity_min` drops low-similarity prefilter pairs |

### Unit tests (Reclaim target)

| Test file | Task | What to verify |
|---|---|---|
| `ReclaimTests/AnalysisEngineTests.swift` (extend) | M2-002, M2-004 | Groups have correct `groupType`; neutral groups have `suggestedKeepID == nil`; explanation tags populated |
| `ReclaimTests/KeepOverrideTests.swift` | M2-009 | `setKeep` moves only the correct asset to "kept"; keep-at-least-one holds; grouping unchanged |
| `ReclaimTests/LargeGroupUXTests.swift` | M2-007 | Groups > threshold default collapsed; `keepAll` marks all members as kept; toggles work after keepAll |
| `ReclaimTests/ExplanationTagTests.swift` | M2-005 | High-sharpness winner gets `sharper` tag; high-resolution winner gets `higherResolution`; neutral group has no explanation tag |
| `ReclaimTests/ProgressiveScanTests.swift` | M2-010 | At least one group emitted before `finished`; final result matches synchronous scan for same input |
| `ReclaimTests/PerformanceBaselineTests.swift` | M2-008 | `measure {}` scan over 1,000 synthetic assets completes within target; asserts no regression on `analysisBatchSize` |

### Verification commands

```
cd /Users/birjoossh/brij/work/photo-deduplicator/DedupEngine && swift test
./scripts/run_checks.sh
# xcodebuild commands to be added to run_checks.sh once iOS test suite is confirmed:
# xcodebuild test -project Reclaim.xcodeproj -scheme Reclaim -destination 'platform=iOS Simulator,name=iPhone 16'
```

---

## Risks and Mitigations

### Risk 1: Thresholds.swift and thresholds-v1.json diverge silently
- **Severity:** High
- **Why it matters:** If `Thresholds.swift` values are not the same as the JSON, the engine uses different values than the config governance artifact expects. Behavior becomes un-auditable (violates TDS-100–TDS-103).
- **Mitigation:** Add a unit test that asserts `Thresholds.hammingThreshold`, `Thresholds.timeWindow`, etc. match the JSON values by parsing the JSON in the test. Flag this as a TASK-X-002 concern.

### Risk 2: Neutral ranking fallback suppressed by tight thresholds
- **Severity:** High
- **Why it matters:** If `neutral_if_margin_below` is set too narrow, many groups that should show neutral will show a confident recommendation, increasing false-positive trust risk (REQ-104, TDS-083, TDS-150).
- **Mitigation:** Unit tests must cover at least one fixture where two assets score within 0.05 of each other and verify neutral is emitted. Threshold values in `thresholds-v1.json` must be treated as behavior-locked (TASK-X-002).

### Risk 3: Progressive emission races cluster finalization
- **Severity:** High
- **Why it matters:** TDS-199 forbids showing a group before its cluster membership is finalized. A group emitted mid-cluster could show inconsistent member counts or rank changes.
- **Mitigation:** The `onClusterFinalized` callback must fire only after the union-find and split-by-feature-print phases for that cluster complete. No incremental adds are permitted. Tests must verify members do not change after a group is emitted.

### Risk 4: Keep-override breaks deletion plan consistency
- **Severity:** Medium
- **Why it matters:** If `setKeep` doesn't atomically update `markedForDeletion`, a race between toggle and setKeep could violate keep-at-least-one or mark a supposed-kept asset for deletion.
- **Mitigation:** `setKeep` is `@MainActor`-isolated (same thread as all other `ReviewViewModel` mutations). Test atomicity: call setKeep and simultaneously check that exactly one asset is kept.

### Risk 5: Large-group collapse threshold is a magic number
- **Severity:** Low
- **Why it matters:** TDS-103 forbids magic numbers in feature code. A hardcoded "5 members" collapse threshold is a behavior decision that should be auditable.
- **Mitigation:** Add `large_group_collapse_threshold` to `thresholds-v1.json` → `presentation` and mirror it in `PresentationConfig`. If the JSON field is omitted, default to 5 with a code comment referencing the config key.

### Risk 6: Performance tests flake on CI
- **Severity:** Low
- **Why it matters:** `measure {}` tests are environment-sensitive and may produce false failures on slow CI agents.
- **Mitigation:** Use a generous multiplier (e.g., 10x the target) for CI assertions; use the strict target only for local developer runs. Document this in `DECISIONS.md`.

---

## Non-Goals for M2

- **Deletion orchestration** (M3 — TASK-M3-001): `confirmDelete` is already wired but the full Photos deletion API handling, partial-success edge cases, and Recently Deleted messaging are M3 work.
- **Freemium paywall and entitlement logic** (M3 — TASK-M3-002, TASK-M3-003): quota tracking stubs exist; full gating logic is M3.
- **Share Extension** (M3 — TASK-M3-004): `ShareExtension/ShareViewController.swift` is not touched in M2.
- **Observability events** (M3 — TASK-M3-005): No new analytics events are wired in M2.
- **Extension/runtime budget tuning** (M3 — TASK-M3-006): Memory constraints under extension runtime pressure are a separate M3 tuning pass.
- **Blurry photo or document-like junk** (v1.1 — REQ-071): Not in v1 scope.
- **Swipe triage mode** (v1.1 — REQ-073): Not in v1 scope.
- **Threshold changes not part of the selected tasks**: No changes to `junk.*` thresholds in this milestone.
- **UI re-design of existing M1 views**: Only minimal targeted changes to `GroupReviewView`, `ScanFlowView`, and `ScanProgressView` per the tasks above. No layout or style overhaul.

---

## Completion Criteria

M2 is complete when all of the following are satisfied:

1. All eight selected tasks have implementation code that passes `swift test` for the `DedupEngine` package and passes all `Tests/ReclaimTests/` tests.
2. `AnalysisEngine.scan` produces groups with `groupType` (exact/near), `groupConfidence`, and a `KeepRecommendation` that correctly applies the neutral fallback.
3. `ReviewGroup` carries `ExplanationTag` data and the `GroupReviewView` renders it.
4. Groups with more than `large_group_collapse_threshold` members default to collapsed in `GroupReviewView`.
5. `ReviewViewModel.keepAll(in:)` and `ReviewViewModel.setKeep(_:in:)` exist and are covered by unit tests.
6. `ScanViewModel.Phase` includes a `.streaming` case and `ScanFlowView` renders partial results.
7. Performance baseline is documented in `DECISIONS.md` and `PerformanceBaselineTests` exists.
8. No threshold values are hard-coded outside of `Thresholds.swift` (which mirrors `thresholds-v1.json`); no magic numbers in feature code.
9. The review agent returns `approved` or `approved_with_minor_notes`.
10. The orchestrator marks M2 done in `workflow/state.json` and `TASKS.md` task statuses are updated to `[x]` for all eight tasks.

---

## Implementer Handoff Notes

### What is already in place (do not re-implement)

- `DedupEngine/Sources/DedupEngine/Clustering.swift` — union-find sliding-window clusterer satisfying TDS-067 (no all-pairs). Already deterministic.
- `DedupEngine/Sources/DedupEngine/QualityScore.swift` — sharpness (Laplacian variance) + resolution score. `bestShot` already picks winner.
- `DedupEngine/Sources/DedupEngine/PerceptualHash.swift` — dHash with Hamming distance.
- `App/Engine/AnalysisEngine.swift` — full two-stage pipeline (dHash cluster → Vision confirmation split → group + junk build). Stage-2 uses `featurePrintDistance` threshold.
- `App/Models/ReviewGroup.swift` — `ReviewGroup`, `ScanResult`, `ReviewCategory`. The `suggestedKeepID` and `preCheckedIDs` fields are the keep/delete model.
- `App/ViewModels/ReviewViewModel.swift` — `toggle`, keep-at-least-one invariant, live totals, `confirmDelete`.
- `App/ViewModels/ScanViewModel.swift` — `Phase` enum with `.scanning`/`.finished`, cancellable progress.
- `App/Views/GroupReviewView.swift` — group card and photo cell grid.
- `App/Views/ScanFlowView.swift` — phase-switching scan flow.
- `config/thresholds-v1.json` — all required threshold sections including `candidate_generation`, `similarity`, `ranking`, `ui_confidence_buckets`, `presentation`, and `streaming`. Values are present and should not be changed without a TASK-X-002 review.
- `TASK-M2-003` (stable group formation) and `TASK-M2-006` (delete-summary view model) are done.

### Key constraints to enforce

- **TDS-009**: Grouping and ranking are separate decisions. Never change group membership in response to a ranking or keep-override operation. `ReviewGroup.members` is immutable after formation.
- **TDS-103**: No magic numbers. Every tunable value must live in `Thresholds.swift` (mirroring the JSON) or in `AppConfig.swift`/`PresentationConfig`/`StreamingConfig`.
- **TDS-199**: Never fire `onClusterFinalized` for a partial cluster. The callback fires once per cluster, after membership is final.
- **REQ-086**: Never present probabilistic suggestions as certainty. The neutral confidence bucket and explanation copy must not use language like "safe to delete."
- **TDS-197**: When the user calls `setKeep`, the `DeletionPlan` re-derives — but the `SimilarityGroup` (and `ReviewGroup.members` list) does not change.

### Data model evolution guide

- `ReviewGroup` gains: `groupType: GroupType`, `groupConfidence: Double`, `keepRecommendation: KeepRecommendation?`. Initialize these in `AnalysisEngine` when building groups. The initializer is called in exactly one place (`AnalysisEngine.scan`).
- `KeepRecommendation` is a new value type in `App/Models/KeepRecommendation.swift`. It is optional on `ReviewGroup` (nil for junk groups, which have no keep semantics).
- `ExplanationTag` is a new enum in `App/Models/ExplanationTag.swift`. The enum cases must align with the signals available in `QualityScore` — do not invent signals that the engine does not compute.

### View changes are surgical, not stylistic

- Only touch `GroupReviewView.swift`, `ScanFlowView.swift`, and `ScanProgressView.swift` for the specific M2 affordances above. Do not re-layout or re-style existing M1 UI.
- New UI copy must stay within the vocabulary of `ui_confidence_buckets` labels in `thresholds-v1.json`.

### Test hygiene

- All new test files go under their respective test targets (`DedupEngineTests/` or `Tests/ReclaimTests/`).
- Use `StubThumbnailLoader`, `StubFeaturePrinter`, and `StubCache` from `Tests/ReclaimTests/Support/TestSupport.swift` as the injection pattern for `AnalysisEngine` tests.
- Progressive scan tests should use a synthetic fixture of at least 10 assets forming 2+ clusters so partial emission is observable.

### TASK-X cross-cutting reminders

- **TASK-X-002**: Any change to `config/thresholds-v1.json` values (not structure) must be noted and fixture coverage updated.
- **TASK-X-003**: If new fixture types are needed (e.g., near-duplicate pairs with known similarity scores), extend `fixtures/manifest.json`.
- **TASK-X-004**: Record collapsed-by-default and keep-all decisions as ADR entries in `DECISIONS.md` before M2 is submitted for review.
