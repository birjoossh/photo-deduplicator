# Milestone M3 — Implementation Plan

**Milestone:** M3
**Status:** IMPLEMENT
**Date:** 2026-06-22
**Planner:** planner-agent
**Iteration:** 0 of 3

---

## 1. Scope

This plan covers every incomplete task in the M3 selection document, plus one mandatory carry-forward bug fix from the M2 review.

### M2 Carry-Forward Fix (MUST be first)

**CF-001: GroupType tautology in AnalysisEngine.swift**
- File: `App/Engine/AnalysisEngine.swift` line 252
- Bug: `let groupType: GroupType = featurePrinter != nil ? .nearDuplicate : .nearDuplicate`
  Both ternary branches resolve to `.nearDuplicate`. The `.exactDuplicate` case is defined in
  `App/Models/GroupType.swift` and classified correctly in `PairConfidence.classify(...)` but is
  never emitted by `buildDuplicateGroups`.
- Fix: Thread the `[PairConfidence]` already returned by `splitByFeaturePrint` up to
  `buildDuplicateGroups`. Compute `maxCloseness = pairConfidences.map(\.closeness).max() ?? 0`.
  If `maxCloseness >= Thresholds.exactDuplicateMin`, emit `.exactDuplicate`; otherwise emit
  `.nearDuplicate`. When `featurePrinter` is nil (no Stage-2), keep the current fallback of
  `.nearDuplicate`.
- Requirements: REQ-041; TDS-037, TDS-069, TDS-070, TDS-071.
- Test: `Tests/ReclaimTests/GroupTypeClassificationTests.swift` (new file, two test cases).

### Selected Tasks

| Task | Description | PRD Requirements | TDS Requirements |
|---|---|---|---|
| TASK-M3-004 | Photos share extension handoff and scoped review flow | REQ-045, REQ-056, REQ-057, REQ-058, REQ-068, REQ-083 | TDS-008, TDS-057, TDS-153, TDS-181, TDS-190 |
| TASK-M3-005 | Privacy-preserving observability events and dimensions | REQ-028–REQ-040 | TDS-125–TDS-145, TDS-182 |
| TASK-M3-006 | Extension/runtime budget validation and large-library perf tuning | REQ-102 | TDS-107, TDS-108, TDS-112, TDS-164 |
| TASK-M3-007 | Release-readiness pass against PRD/TDS checklists | REQ-116, REQ-118 | TDS-165–TDS-191 |
| TASK-X-001 | Keep full-traceability-matrix.md current | — | — |
| TASK-X-002 | Threshold changes require fixture review | TDS-100, TDS-101, TDS-102 | — |
| TASK-X-003 | Expand fixtures/manifest.json | TDS-147–TDS-163 | — |
| TASK-X-004 | ADRs for threshold/ranking/scope changes | — | — |

### Already Complete in M3 (do not re-implement)

- TASK-M3-001: Deletion orchestration
- TASK-M3-002: Freemium quota tracking and entitlement model
- TASK-M3-003: Paywall timing at pre-delete summary

---

## 2. Requirement Coverage

### CF-001 (GroupType tautology fix)

| Requirement | Description | How satisfied |
|---|---|---|
| REQ-041 | Find near-duplicates and junk beyond Apple | `.exactDuplicate` emitted when feature-print closeness >= `Thresholds.exactDuplicateMin` |
| TDS-069 | Input: candidate pairs | `PairConfidence` records already produced by `splitByFeaturePrint` |
| TDS-070 | Output: scored pairs with pair confidence | `maxCloseness` derived from `PairConfidence.closeness` |
| TDS-071 | Separate exact-duplicate and near-duplicate scoring paths | Ternary now branches on `maxCloseness >= Thresholds.exactDuplicateMin` |

### TASK-M3-004 (Share Extension)

| Requirement | Description | How satisfied |
|---|---|---|
| REQ-045 | Support share-sheet entry | `ShareViewController` + `AppModel.handleURL` scaffold already wired |
| REQ-056 | Share-sheet multi-select entry | `ShareViewController.collectFilenames` handles multiple NSExtensionItems |
| REQ-057 | Analyze only provided selection | `AppModel.makeSharedScanViewModel` calls `library.fetchAssets(withIdentifiers:)` |
| REQ-058 | Reuse same review/summary/delete semantics | `SharedScanFlowView` reuses `GroupReviewView`, `ScanProgressView` |
| REQ-068 | Share Extension in MVP | End-to-end flow exists; integration test validates scope isolation |
| REQ-083 | Extension scope isolation | Integration test asserts non-selected library assets are excluded |
| TDS-008 | Share-extension sessions scoped only to provided assets | Verified by `ShareExtensionIntegrationTests` |
| TDS-057 | Must never widen scope to full library | Test asserts `fetchAssets(withIdentifiers:)` only returns matching IDs |
| TDS-153 | Share-extension scoped analysis flow | Integration test covers the full handoff path |
| TDS-181 | Share extension milestone deliverable | Milestone closes with passing integration test |
| TDS-190 | Share-extension scoping tested separately from full-library scanning | `ShareExtensionIntegrationTests.swift` is a dedicated file |

### TASK-M3-005 (Observability)

| Requirement | Description | How satisfied |
|---|---|---|
| REQ-028 | Track time to first delete | `ObservabilityEvent.scanStarted` + `deleteConfirmed` timestamps |
| REQ-029 | Track reclaimable space surfaced | `ObservabilityEvent.deleteSummaryShown` dimension carries reclaimable bytes bucket |
| REQ-030 | Track review-to-delete conversion | `reviewOverridePerformed` and `deleteConfirmed` events |
| REQ-031 | Track free-to-paid conversion | `paywallShown` + `purchaseCompleted` events |
| REQ-032 | Track retained usage | `scanCompleted` with `ObservabilityDimension.appVersion` |
| REQ-033 | Track crash-free sessions | `scanFailed` event for non-crash failures; crash-free rate inferred at server |
| REQ-034 | Track scan time per 1k assets | `scanCompleted` carries `ObservabilityDimension.scanDurationBucket` |
| REQ-035 | Track false-positive complaints | `reviewOverridePerformed` event |
| REQ-036 | Track delete-cancel after grouped suggestions | `deleteCanceled` event |
| REQ-037 | Track share-extension completion | `ObservabilityDimension.entrySource` set to `.shareExtension` on `scanStarted` |
| REQ-038 | Track manual overrides | `reviewOverridePerformed` event |
| REQ-039 | Track permission/platform failure deletes | `deleteFailed` event |
| REQ-040 | Track abandonment on large groups | `reviewOverridePerformed` + group-count dimension |
| TDS-125 | Scan started event | `ObservabilityEvent.scanStarted` |
| TDS-126 | Scan completed event | `ObservabilityEvent.scanCompleted` |
| TDS-127 | Scan failed event | `ObservabilityEvent.scanFailed` |
| TDS-128 | Group count produced | `ObservabilityEvent.groupCountProduced` |
| TDS-129 | Junk count produced | `ObservabilityEvent.junkCountProduced` |
| TDS-130 | Review override performed | `ObservabilityEvent.reviewOverridePerformed` |
| TDS-131 | Delete summary shown | `ObservabilityEvent.deleteSummaryShown` |
| TDS-132 | Paywall shown | `ObservabilityEvent.paywallShown` |
| TDS-133 | Purchase completed | `ObservabilityEvent.purchaseCompleted` |
| TDS-134 | Delete confirmed | `ObservabilityEvent.deleteConfirmed` |
| TDS-135 | Delete canceled | `ObservabilityEvent.deleteCanceled` |
| TDS-136 | Delete failed | `ObservabilityEvent.deleteFailed` |
| TDS-137 | Entry source dimension | `ObservabilityDimension.EntrySource` enum (.fullLibrary, .shareExtension) |
| TDS-138 | Asset scope size dimension | `ObservabilityDimension.assetScopeSize` (bucketed int, not exact) |
| TDS-139 | Bucket type dimension | `ObservabilityDimension.BucketType` enum (.day, .week, .month, .year, .shareExtension) |
| TDS-140 | Scan duration bucket dimension | `ObservabilityDimension.ScanDurationBucket` enum (sub1s, sub5s, sub15s, over15s) |
| TDS-141 | Entitlement state dimension | `ObservabilityDimension.EntitlementState` enum (.free, .paid, .trial) |
| TDS-142 | App version and threshold config version dimension | `ObservabilityDimension.appVersion` + `thresholdConfigVersion` strings |
| TDS-143 | No remote transmission of asset bytes | `ObservabilityLogger` must not carry any image data; enforced by type design |
| TDS-144 | No logging of sensitive filenames or thumbnails | All event/dimension types are coarse numeric buckets or enums; no strings from PHAsset |
| TDS-145 | Analytics must avoid reconstructable personal content | Enforced by review of `ObservabilityLogger` call sites; verified in `ObservabilityTests` |
| TDS-182 | Observability and performance tuning milestone deliverable | Closes with `ObservabilityLogger` and passing tests |

### TASK-M3-006 (Performance)

| Requirement | Description | How satisfied |
|---|---|---|
| REQ-102 | Background and extension budgets constrain scans | Extension memory ceiling test asserts engine never needs more than threshold |
| TDS-107 | Memory headroom during scan | Existing test `testRepeatedScansDoNotAccumulateMemory` extended with XCTMetric assertion |
| TDS-108 | Progressive results | Already implemented in M2; test confirms extension path uses same streaming config |
| TDS-112 | CI performance budget | `PerformanceBaselineTests` extended with explicit extension-context simulation |
| TDS-164 | Extension runtime pressure | New test simulates 120 MB ceiling; verifies engine exits cleanly within budget |

### TASK-M3-007 (Release Readiness)

| Requirement | Description | How satisfied |
|---|---|---|
| REQ-116 | Acceptance mirrored in specs and tests | Traceability matrix current; each TDS-165–TDS-170 row verified |
| REQ-118 | Permission/failure/paywall states explicitly designed | TDS-113–TDS-124 checklist reviewed; gaps documented |
| TDS-165–TDS-170 | Traceability and coverage rules | Matrix audit confirms each acceptance criterion has a test |
| TDS-183–TDS-186 | Architecture invariants (no cloud, no auto-delete, no background scan, no gallery mgmt) | Release checklist items verified against codebase |
| TDS-187–TDS-191 | Final invariants (code structure, threshold config, failure states, scope isolation, separation of concerns) | Each confirmed or gap documented |

### TASK-X-001 / TASK-X-002 / TASK-X-003 / TASK-X-004

These are maintenance obligations:
- X-001: `full-traceability-matrix.md` updated to include M3 events (TDS-125–TDS-142, TDS-182).
- X-002: If `thresholds-v1.json` is modified, matching `fixtures/manifest.json` entries are reviewed and a new ADR entry is written.
- X-003: Three new fixture entries added to `fixtures/manifest.json`.
- X-004: Two new ADR entries written in `DECISIONS.md`.

---

## 3. Touched Files

### New files to create

| File | Purpose |
|---|---|
| `App/Services/ObservabilityLogger.swift` | `ObservabilityEvent` enum (13 cases), `ObservabilityDimension` namespace (6 sub-types), `ObservabilityLogging` protocol, `ObservabilityLogger` production implementation (no-op sink by default, injectable), privacy contract enforced by type system |
| `Tests/ReclaimTests/GroupTypeClassificationTests.swift` | Two tests for CF-001: exactDuplicate emitted when closeness >= Thresholds.exactDuplicateMin, nearDuplicate emitted otherwise |
| `Tests/ReclaimTests/ShareExtensionIntegrationTests.swift` | End-to-end share handoff test: write selection via AppGroupBridge, consume via AppModel, verify scoped fetchAssets returns only matching IDs, verify non-selected library assets never appear |
| `Tests/ReclaimTests/ObservabilityTests.swift` | Spy-based tests verifying each of the 13 events and 6 dimensions can be emitted and that no PHAsset filenames or image data appear in logged payloads |

### Existing files to modify

| File | Change |
|---|---|
| `App/Engine/AnalysisEngine.swift` | Fix CF-001: pass `[PairConfidence]` from `splitByFeaturePrint` through to `buildDuplicateGroups`; replace tautology at line 252 with threshold-keyed branch |
| `Tests/ReclaimTests/PerformanceBaselineTests.swift` | Add `testExtensionMemoryCeiling` test that runs a 500-asset scan with the extension-memory profile (no Vision, batch size 200) and asserts it completes within CI budget and does not spike memory beyond 120 MB proxy |
| `DECISIONS.md` | Append ADR-M3-001 (GroupType classification fix) and ADR-M3-002 (observability event design and privacy posture) |
| `fixtures/manifest.json` | Add three new fixture entries: share-extension scope isolation, exact-vs-near GroupType classification, observability event sequence |
| `full-traceability-matrix.md` | Add M3 rows for TDS-125–TDS-145, TDS-182, and confirm share extension rows (TDS-153, TDS-181, TDS-190) are correctly attributed to M3 |
| `TASKS.md` | Update status fields for TASK-M3-004, TASK-M3-005, TASK-M3-006, TASK-M3-007, TASK-X-001, TASK-X-002, TASK-X-003, TASK-X-004 from `[ ]` to `[x]` after implementation |

### Files to read but NOT modify

- `App/Services/AppGroupBridge.swift` — already correct; used by new integration test
- `App/AppModel.swift` — already correct; `handleURL` and `makeSharedScanViewModel` are complete
- `App/Views/SharedScanFlowView.swift` — already correct
- `ShareExtension/ShareViewController.swift` — already correct; scope isolation is enforced at `resolveLocalIdentifiers`
- `config/thresholds-v1.json` — read for `exactDuplicateMin` value (0.985); only modified if perf tuning requires it (with ADR)

---

## 4. Implementation Order

Implement strictly in this sequence. Each step must compile and pass its tests before proceeding.

### Step 1: CF-001 — Fix GroupType tautology (prerequisite for Step 2 test)

1. In `buildDuplicateGroups`, add a parameter `pairConfidences: [PairConfidence]` (default `[]` for callers that don't pass Stage-2 results).
2. At the call site in `scan(...)` where Stage-2 refines clusters, change:
   ```
   let (subclusters, _) = await splitByFeaturePrint(...)
   ```
   to capture the confidences:
   ```
   let (subclusters, clusterConfidences) = await splitByFeaturePrint(...)
   ```
   Store them by cluster identity (e.g., as a `[Set<String>: [PairConfidence]]` map or pass them alongside the cluster array into `buildDuplicateGroups`).
3. In `buildDuplicateGroups`, compute:
   ```
   let maxCloseness = pairConfidences.map(\.closeness).max() ?? 0.0
   let groupType: GroupType = maxCloseness >= Thresholds.exactDuplicateMin ? .exactDuplicate : .nearDuplicate
   ```
   When `featurePrinter` is nil, `pairConfidences` is empty, `maxCloseness` is 0, and the branch falls to `.nearDuplicate` — preserving existing behavior.
4. Remove the stale comment at line 253–257 (the "feature-print closeness would be more precise" note); replace with a comment citing CF-001, REQ-041, and TDS-071.
5. Write `Tests/ReclaimTests/GroupTypeClassificationTests.swift` (see Tests section).

### Step 2: TASK-M3-004 — Share Extension integration test

The structural scaffold is complete. What is missing is the dedicated integration test (TDS-190).

1. Write `Tests/ReclaimTests/ShareExtensionIntegrationTests.swift`.
2. The test must:
   a. Instantiate `MockPhotoLibrary` with a mix of "shared" and "unshared" assets.
   b. Write a `SharedSelection` (only the shared IDs) via `AppGroupBridge(defaults: freshDefaults())`.
   c. Call `AppModel.consumePendingSelection()` (or simulate the `handleURL` path).
   d. Call `AppModel.makeSharedScanViewModel()`.
   e. Assert the resulting `ScanViewModel` only operates on the shared assets.
   f. Assert no unshared library asset appears in the scan input.
3. Also add a zero-match test: when `SharedSelection.assetIdentifiers` contains IDs that do not exist in the library, `makeSharedScanViewModel()` returns nil.
4. Confirm `ScopeIsolationTests.testFetchWithNonExistentIDsReturnsEmpty` already covers the library-level contract; the new test covers the AppModel-level handoff contract.

### Step 3: TASK-M3-005 — Observability layer

1. Create `App/Services/ObservabilityLogger.swift` with:
   - `ObservabilityLogging` protocol with a single method `log(event: ObservabilityEvent, dimensions: [ObservabilityDimension])`.
   - `enum ObservabilityEvent` with 13 cases matching TDS-125–TDS-136 (see Requirement Coverage section for exact names).
   - `enum ObservabilityDimension` with 6 sub-types matching TDS-137–TDS-142 (nested enums for typed dimensions).
   - `struct ObservabilityLogger: ObservabilityLogging` with a no-op default implementation (the production sink is out of scope for v1 without a chosen analytics vendor; the protocol is the contract).
   - Privacy invariants enforced by the type system: all parameters are `enum` cases or `Int`/`Double` scalar buckets. No `String` parameters that could carry filenames. No `Data` parameters.
2. Wire call sites: `ScanViewModel` emits `scanStarted`/`scanCompleted`/`scanFailed`/`groupCountProduced`/`junkCountProduced`. `ReviewViewModel` emits `reviewOverridePerformed`. Delete confirmation path emits `deleteSummaryShown`/`deleteConfirmed`/`deleteCanceled`/`deleteFailed`. Paywall path emits `paywallShown`/`purchaseCompleted`.
3. Inject `ObservabilityLogging` via `AppModel` initializer (optional parameter, defaults to `ObservabilityLogger()`).
4. Write `Tests/ReclaimTests/ObservabilityTests.swift` (see Tests section).

### Step 4: TASK-M3-006 — Performance validation

1. Extend `Tests/ReclaimTests/PerformanceBaselineTests.swift` with `testExtensionMemoryCeiling`:
   - Build 500 synthetic assets (extension-realistic load: ~half a typical selection).
   - Run the engine with no `featurePrinter` (mirrors extension memory profile per `ShareViewController.swift` comment about the ~120 MB ceiling).
   - Assert completion within 30-second CI budget.
   - If `XCTMetric` is unavailable in the test host, use a proxy: verify 5 sequential runs of 100 assets complete in under 10 seconds total.
2. Confirm existing `testSynthetic1000AssetScanCompletes` still passes.
3. Confirm `AnalysisConfig.analysisBatchSize <= 200` and `thumbnailMaxDimension <= 256` guard tests still pass.
4. If any tuning is needed (thresholds-v1.json or AnalysisConfig), document in ADR-M3-003 (new ADR under TASK-X-002/X-004). Do not tune unless tests demonstrate a real budget violation.

### Step 5: TASK-X-003 — Expand fixtures/manifest.json

Add three new fixture entries to `fixtures/manifest.json`:

1. `share-extension-scope-001`: Two asset IDs provided via share extension; one additional library asset that must be excluded. Expected: only the two shared assets appear in scan result.
2. `grouptype-exact-001`: Two assets with `expected_group_type: "exact_duplicate"`. Notes: feature-print closeness >= 0.985.
3. `grouptype-near-002`: Two assets with `expected_group_type: "near_duplicate"`. Notes: feature-print closeness between 0.88 and 0.985.

### Step 6: TASK-X-004 — Write ADRs

Append to `DECISIONS.md`:

1. **ADR-M3-001: GroupType Classification Fix**
   - Status: Decided
   - Refs: CF-001, REQ-041, TDS-037, TDS-069–TDS-071
   - Decision: GroupType now derived from maximum intra-cluster feature-print closeness via `PairConfidence` records. Threshold: `Thresholds.exactDuplicateMin` (0.985 in thresholds-v1.json).
   - Rationale: The tautology meant `.exactDuplicate` was never emitted despite being modeled and classified correctly at the pair level.
   - Test coverage: `GroupTypeClassificationTests.swift`.

2. **ADR-M3-002: Observability Event Design and Privacy Posture**
   - Status: Decided
   - Refs: TASK-M3-005, REQ-028–REQ-040, TDS-125–TDS-145
   - Decision: Events and dimensions are fully typed enums and scalar buckets. No string parameters that could carry PHAsset filenames or user-identifiable data. Production sink is a no-op until an analytics vendor is selected (post-v1). Protocol-based injection enables test spy verification.
   - Rationale: TDS-143–145 prohibit transmitting asset bytes, filenames, and reconstructable personal content. Typed parameters enforce this at compile time rather than relying on developer discipline at call sites.

### Step 7: TASK-X-001 — Update full-traceability-matrix.md

1. Add rows for REQ-028 through REQ-040 that are currently listed as M3 but lack M3 task column entries: confirm `Milestone = M3` and `Verification = Event validation` for each.
2. Add rows or update existing rows for TDS-125–TDS-145 and TDS-182, attributed to `TASK-M3-005`.
3. Confirm TDS-153, TDS-181, TDS-190 rows list `TASK-M3-004` as owner.
4. Confirm TDS-107, TDS-108, TDS-112, TDS-164 rows list `TASK-M3-006` as owner.
5. Confirm TDS-165–TDS-191 rows list `TASK-M3-007` as owner.

### Step 8: TASK-M3-007 — Release-readiness pass

This is a checklist review pass, not a code implementation pass. The implementer must:

1. Walk TDS-165–TDS-191 (see prd.md and tds.md) and for each item write a brief evidence note in `workflow/milestone-M3.feedback.md` confirming it is satisfied or documenting it as a known limitation.
2. Specifically verify:
   - TDS-183: Grep codebase for any network call. Must be zero.
   - TDS-184: Confirm no deletion path exists without user confirmation dialog.
   - TDS-185: Confirm no background scan task.
   - TDS-186: Confirm no gallery management feature.
   - TDS-187: Confirm invariants exist as code structure (separation of engine/ranking/deletion).
   - TDS-188: Confirm `config/thresholds-v1.json` is the canonical versioned artifact.
   - TDS-189: Confirm `PhotoAuthStatus` denied/limited states have explicit UI handling.
   - TDS-190: Confirm `ShareExtensionIntegrationTests` file exists and passes.
   - TDS-191: Confirm `AnalysisEngine`, `buildDuplicateGroups`, deletion orchestrator, and paywall are separate types/functions (they are).
3. Document any gaps found as explicit known limitations.

### Step 9: TASKS.md status update

Update all completed task checkboxes from `[ ]` to `[x]` for:
- TASK-M3-004, TASK-M3-005, TASK-M3-006, TASK-M3-007
- TASK-X-001, TASK-X-002, TASK-X-003, TASK-X-004

---

## 5. Tests

### GroupTypeClassificationTests.swift (new — CF-001)

**File:** `Tests/ReclaimTests/GroupTypeClassificationTests.swift`

| Test name | What it verifies | Setup |
|---|---|---|
| `testExactDuplicateEmittedWhenClosenessAtThreshold` | `buildDuplicateGroups` returns a group with `.exactDuplicate` when `PairConfidence.closeness >= Thresholds.exactDuplicateMin` | `StubFeaturePrinter` returns distance `0.0` (closeness 1.0) for two assets in a burst; engine with `featurePrinter` set; assert `result.groups(in: .duplicates).first?.groupType == .exactDuplicate` |
| `testNearDuplicateEmittedWhenClosenessBelow` | `buildDuplicateGroups` returns `.nearDuplicate` when closeness is between `Thresholds.clusterLinkMin` and `Thresholds.exactDuplicateMin` | `StubFeaturePrinter` returns distance `0.05` (closeness 0.95, below exactDuplicateMin 0.985); assert `groupType == .nearDuplicate` |

Note: `StubFeaturePrinter` already exists in `Tests/ReclaimTests/Support/TestSupport.swift`. It returns `0.0` for same visual class and `1.0` for different class. A new parametric stub variant may be needed in `TestSupport.swift` to return a precise distance value (e.g., `FixedDistanceFeaturePrinter`).

### ShareExtensionIntegrationTests.swift (new — TASK-M3-004)

**File:** `Tests/ReclaimTests/ShareExtensionIntegrationTests.swift`

| Test name | What it verifies | Setup |
|---|---|---|
| `testSharedAssetsOnlyReachScanScope` | AppModel.makeSharedScanViewModel returns a VM scoped only to shared IDs (TDS-190, TDS-057) | MockPhotoLibrary with assets ["A","B","C"]; SharedSelection with ["A","B"]; assert scan VM assets are exactly ["A","B"] |
| `testNonSharedLibraryAssetsNeverLeak` | No unshared asset appears in scan input | Same setup; assert "C" never appears in any group member |
| `testZeroMatchReturnsNilViewModel` | makeSharedScanViewModel returns nil when IDs don't exist in library | SharedSelection with ["GHOST-1"]; MockPhotoLibrary with only "A","B","C"; assert return is nil |
| `testConsumeClears` | Selection is consumed exactly once (already covered in AppGroupBridgeTests; verify at AppModel level) | Write selection, call consumePendingSelection twice; assert pendingSharedAssetIDs is set on first call, nil on second |

### ObservabilityTests.swift (new — TASK-M3-005)

**File:** `Tests/ReclaimTests/ObservabilityTests.swift`

| Test name | What it verifies | Setup |
|---|---|---|
| `testAllThirteenEventsAreLoggable` | Each of the 13 event cases can be constructed and passed to `ObservabilityLogging.log` | Spy implementation; loop through all cases; assert spy captured 13 events |
| `testSixDimensionTypesAreCoverable` | Each dimension type compiles and carries a valid value | Construct one value for each of 6 dimension sub-types; verify no compile error and spy receives them |
| `testNoStringParameterOnAnyEventOrDimension` | Privacy invariant: event/dimension types must not have `String` parameters that could carry PHAsset data | Structural: use Mirror reflection on each event case to assert zero associated String values |
| `testScanStartedEmittedByEngine` | `ObservabilityEvent.scanStarted` is emitted when a scan begins | Inject spy via AppModel (or ScanViewModel); call `vm.start()`; assert spy received `scanStarted` |
| `testScanCompletedEmittedAfterFinishedPhase` | `ObservabilityEvent.scanCompleted` is emitted when scan finishes | Same spy setup; await `scanVM.phase == .finished`; assert `scanCompleted` logged |

Note: The `testNoStringParameterOnAnyEventOrDimension` test may be enforced structurally rather than reflectively if all event associated values use typed enums. In that case replace with a compile-time assertion comment and a simpler test that calls `log` with all events and verifies spy receives them.

### PerformanceBaselineTests.swift (extension — TASK-M3-006)

| Test name | What it verifies |
|---|---|
| `testExtensionMemoryCeiling` | 500-asset scan with no featurePrinter (extension profile) completes within 30s CI budget |
| `testAnalysisBatchSizeDoesNotExceedTunedValue` | (existing — must still pass) |
| `testThumbnailMaxDimensionDoesNotExceedTunedValue` | (existing — must still pass) |
| `testAnalysisBatchSizeMatchesStreamingConfig` | (existing — must still pass) |
| `testSynthetic1000AssetScanCompletes` | (existing — must still pass) |
| `testRepeatedScansDoNotAccumulateMemory` | (existing — must still pass) |

---

## 6. Risks

### Risk 1: Passing PairConfidence through the cluster loop (CF-001)

**Problem:** `splitByFeaturePrint` returns `([String], [PairConfidence])` per cluster. The outer `scan(...)` loop aggregates subclusters from multiple Stage-1 clusters into a flat `refined` array. If confidences are aggregated incorrectly (e.g., all confidences mixed across all clusters), the `maxCloseness` for one cluster could be contaminated by another cluster's pairs.

**Mitigation:** Keep confidences per-subcluster. A clean approach: change the Stage-2 loop to produce `[(subcluster: [String], confidences: [PairConfidence])]`, then iterate that when calling `buildDuplicateGroups`. The GroupTypeClassificationTests will catch cross-cluster contamination.

### Risk 2: StubFeaturePrinter returns only 0.0 or 1.0 distances

**Problem:** The existing `StubFeaturePrinter` in TestSupport.swift maps same-class to 0.0 and different-class to 1.0. It cannot produce intermediate distances (e.g., 0.05 for the near-duplicate test case).

**Mitigation:** Add `FixedDistanceFeaturePrinter` to TestSupport.swift that takes a `[String: [String: Float]]` distance map or a single fixed `Float` return value. This is a test-only addition; do not modify production code.

### Risk 3: resolveLocalIdentifiers silent zero-match (TASK-M3-004)

**Problem:** `ShareViewController.resolveLocalIdentifiers` enumerates the full PHAsset library and matches by `originalFilename`. In the test environment (MockPhotoLibrary), PHAsset is not involved. If the extension sends IDs from a scenario where `resolveLocalIdentifiers` finds zero matches (e.g., limited-access authorization), `writeSelection([])` is called and the main app receives an empty selection.

**Mitigation:** The integration test uses `AppGroupBridge` directly (writing identifiers without going through `resolveLocalIdentifiers`). This is correct — the AppGroupBridge contract is what `AppModel` consumes; the filename-resolution step inside the extension is tested separately at the unit level (already covered in `AppGroupBridgeTests.testDecodesExtensionShapedPayload`). The `testZeroMatchReturnsNilViewModel` test explicitly covers the zero-match case at the AppModel level.

### Risk 4: Observability call sites require injecting the logger into multiple ViewModels

**Problem:** `ScanViewModel`, `ReviewViewModel`, and the delete confirmation path are constructed in `LibraryViewModel.makeScanViewModel(for:)` and `AppModel.makeSharedScanViewModel()`. Injecting `ObservabilityLogging` into each requires plumbing it through `AppModel` → `LibraryViewModel` → factory methods.

**Mitigation:** Inject `ObservabilityLogging` as an optional parameter to `AppModel.init`. Pass it into `LibraryViewModel.init`. From there, thread it into `ScanViewModel` and `ReviewViewModel` constructors. All constructors already accept injected dependencies (this follows the existing pattern for `cache`, `library`, `store`). Default to `ObservabilityLogger()` (no-op) so existing tests require no changes unless they explicitly test event emission.

### Risk 5: XCTMetric unavailable for memory assertions (TASK-M3-006)

**Problem:** `XCTMemoryMetric` and `XCTCPUMetric` require a physical device or certain simulator configurations; they may not be available in the CI environment used here.

**Mitigation:** Use the established pattern from `testSynthetic1000AssetScanCompletes`: measure wall-clock time, not memory via XCTMetric. For memory, use the proxy test `testRepeatedScansDoNotAccumulateMemory` (5 sequential 100-asset scans — if memory leaked the process would OOM before all 5 completed). Document in ADR-M2-002 note that the 120 MB ceiling is enforced architecturally (no Vision in extension, batch size 200, no thumbnail caching in extension) rather than via a runtime assertion.

### Risk 6: ObservabilityLogger type API locking in before a vendor is chosen

**Problem:** If the v1 no-op logger ships and a vendor is chosen post-launch, the event schema might need to change, requiring a breaking API change to call sites.

**Mitigation:** This is explicitly accepted scope. TDS-182 requires the observability layer to exist; it does not require a live analytics vendor for v1. The protocol-based design means the production sink can be swapped without touching call sites. Document this in ADR-M3-002.

---

## 7. Non-Goals

The following are explicitly out of scope for M3:

- Wiring `ObservabilityLogger` to a live analytics backend (Mixpanel, Amplitude, etc.). The production sink is a no-op in v1.
- Implementing swipe triage mode (REQ-073, TDS-089 — v1.1 scope).
- Implementing blur or document-like junk detection (REQ-071 — v1.1 scope).
- Cross-device or cloud deduplication (REQ-074, TDS-183 — future scope).
- Background full-library scan (REQ-112, TDS-185 — out of v1 scope).
- Changing the `resolveLocalIdentifiers` filename-matching strategy in `ShareViewController`. The existing approach is documented and working within the ~120 MB ceiling. Improvements to the extension's share-sheet interaction model (e.g., using PHPickerViewController) are v1.1 scope.
- Any new threshold value changes to `thresholds-v1.json` unless a TASK-M3-006 test reveals a real budget violation.
- Fixing any non-CF-001 issues identified in earlier milestones' feedback.
- iPad-specific or Mac Catalyst optimization (REQ-017, TDS-001).

---

## 8. Completion Criteria

A task is complete when ALL of the following are true for that task.

### CF-001 (GroupType tautology fix)

- `AnalysisEngine.swift` line 252 no longer contains a tautology.
- `GroupTypeClassificationTests.testExactDuplicateEmittedWhenClosenessAtThreshold` passes.
- `GroupTypeClassificationTests.testNearDuplicateEmittedWhenClosenessBelow` passes.
- All existing `AnalysisEngineTests` still pass (no regression).

### TASK-M3-004 (Share Extension)

- `Tests/ReclaimTests/ShareExtensionIntegrationTests.swift` exists and all four tests pass.
- No existing test in `ScopeIsolationTests` or `AppGroupBridgeTests` is broken.
- `full-traceability-matrix.md` shows TDS-190 ownership confirmed as TASK-M3-004.

### TASK-M3-005 (Observability)

- `App/Services/ObservabilityLogger.swift` exists.
- `ObservabilityEvent` enum has exactly 13 cases matching TDS-125–TDS-136.
- `ObservabilityDimension` namespace has exactly 6 sub-types matching TDS-137–TDS-142.
- `ObservabilityLogging` protocol defined; `ObservabilityLogger` default implementation compiles.
- No event or dimension type carries a `String` parameter (enforced by type design, not just convention).
- All five `ObservabilityTests` pass.
- At least `scanStarted` and `scanCompleted` are wired in `ScanViewModel` (others may use the no-op logger at call sites for v1 but must be wired).

### TASK-M3-006 (Performance)

- `testExtensionMemoryCeiling` passes within CI budget.
- `testSynthetic1000AssetScanCompletes` still passes (no regression from CF-001 changes).
- All existing `PerformanceBaselineTests` pass.

### TASK-M3-007 (Release Readiness)

- Every TDS-165–TDS-191 item has a brief evidence note or an explicit known-limitation note written in `workflow/milestone-M3.feedback.md` (the reviewer may write these, but the implementer must raise any blocking gaps).
- No net-new TDS item is left without a mapped owner in `full-traceability-matrix.md`.

### TASK-X-001

- `full-traceability-matrix.md` contains rows for REQ-028–REQ-040 and TDS-125–TDS-145 attributed to M3.

### TASK-X-002

- If `thresholds-v1.json` is changed, a corresponding fixture review note exists and an ADR is written.
- If `thresholds-v1.json` is NOT changed (expected case), TASK-X-002 is complete by attestation in the handoff section of this plan.

### TASK-X-003

- `fixtures/manifest.json` contains the three new entries: `share-extension-scope-001`, `grouptype-exact-001`, `grouptype-near-002`.

### TASK-X-004

- `DECISIONS.md` contains ADR-M3-001 and ADR-M3-002.

---

## 9. Implementer Handoff

### What exists and is correct — do not touch

- `ShareExtension/ShareViewController.swift` — correct. The scope-narrowing happens at `resolveLocalIdentifiers`.
- `App/Services/AppGroupBridge.swift` — correct. `consumeSelection()` is the consume-once contract.
- `App/AppModel.swift` — correct. `handleURL`, `consumePendingSelection`, `makeSharedScanViewModel` are complete.
- `App/Views/SharedScanFlowView.swift` — correct. No changes needed.
- `Tests/ReclaimTests/AppGroupBridgeTests.swift` — all four tests are correct. Do not modify.
- `Tests/ReclaimTests/ScopeIsolationTests.swift` — all tests are correct. The new integration test supplements, not replaces, these.
- `config/thresholds-v1.json` — do not modify unless Step 4 (perf validation) reveals a real budget violation.

### What must be implemented (in order)

1. **CF-001**: Edit `App/Engine/AnalysisEngine.swift`. Change the Stage-2 loop in `scan(...)` to capture `clusterConfidences`. Add `pairConfidences: [PairConfidence]` parameter to `buildDuplicateGroups`. Replace the tautology at line 252 with `maxCloseness >= Thresholds.exactDuplicateMin`. Write `GroupTypeClassificationTests.swift`.

2. **TASK-M3-004**: Write `ShareExtensionIntegrationTests.swift`. If you need a parametric distance stub, add `FixedDistanceFeaturePrinter` to `TestSupport.swift`. No production code changes needed.

3. **TASK-M3-005**: Write `App/Services/ObservabilityLogger.swift`. Add `ObservabilityLogging` parameter to `AppModel.init` (optional, defaults to `ObservabilityLogger()`). Thread it into `LibraryViewModel` and then into `ScanViewModel`. Wire at minimum `scanStarted` (at `vm.start()`) and `scanCompleted` (when phase becomes `.finished`). Write `ObservabilityTests.swift`.

4. **TASK-M3-006**: Add `testExtensionMemoryCeiling` to `PerformanceBaselineTests.swift`. Run all existing perf tests; fix any regressions from CF-001.

5. **TASK-X-003**: Edit `fixtures/manifest.json`. Append three fixture objects (see Step 5 in Implementation Order).

6. **TASK-X-004**: Edit `DECISIONS.md`. Append ADR-M3-001 and ADR-M3-002.

7. **TASK-X-001**: Edit `full-traceability-matrix.md`. Add/confirm M3 rows for observability and share extension TDS items.

8. **TASK-M3-007**: Walk TDS-165–TDS-191. Write evidence notes or known-limitation flags into `workflow/milestone-M3.feedback.md`.

9. **TASKS.md**: Flip `[ ]` to `[x]` for all eight tasks.

### Key values to use (do not invent)

- `Thresholds.exactDuplicateMin` maps to `config/thresholds-v1.json → similarity.exact_duplicate_min = 0.985`.
- `Thresholds.clusterLinkMin` maps to `config/thresholds-v1.json → similarity.cluster_link_min = 0.88`.
- Extension memory ceiling: ~120 MB (documented in `ShareViewController.swift` comment line 7).
- App Group ID: `group.com.brijgupta.reclaim` (from `DECISIONS.md`).
- URL scheme: `reclaim` (from `DECISIONS.md`).

### Test execution before handing to review

Run the full test suite. The implementer must confirm:
```
xcodebuild test -scheme Reclaim -destination 'platform=iOS Simulator,name=iPhone 16'
```
All tests pass. No new warnings are introduced. If the CI environment cannot run the test host, at minimum confirm all new test files compile cleanly.

### Handoff to review-agent

After completing all steps, write `workflow/milestone-M3.feedback.md` (the review-agent will overwrite with formal feedback, but the implementer should leave a self-review note). Confirm:
- CF-001 is fixed and tested.
- `GroupTypeClassificationTests.swift` exists with two passing tests.
- `ShareExtensionIntegrationTests.swift` exists with four passing tests.
- `ObservabilityLogger.swift` exists with 13 events and 6 dimensions.
- `ObservabilityTests.swift` exists with five passing tests.
- `PerformanceBaselineTests.swift` extended with one new test.
- `fixtures/manifest.json` has three new entries.
- `DECISIONS.md` has ADR-M3-001 and ADR-M3-002.
- `full-traceability-matrix.md` updated.
- `TASKS.md` checkboxes updated.
- TDS-165–TDS-191 evidence documented.
