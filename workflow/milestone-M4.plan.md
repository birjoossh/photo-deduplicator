# Milestone M4 — Implementation Plan

**Milestone:** M4
**Status:** PLAN
**Date:** 2026-06-22
**Planner:** planner-agent
**Iteration:** 0 of 3

---

## 1. Scope and Goal

This plan covers all six tasks in the M4 selection. Each closes a verified gap found
after M1–M3 sign-off (see `tds.md` §17, TDS-201 through TDS-209).

The goal of M4 is to make six behaviours true that were previously assumed-complete:
1. First reviewable groups appear well before full ingest completes (true progressive emission).
2. Bucket browser shows per-bucket scan status and reclaimable estimate, not just total size.
3. Cancelling a scan shows partial results rather than an empty screen.
4. Neutral/low-confidence groups never arrive with removals pre-checked.
5. Junk detection is user-togglable from Settings, default ON.
6. Home library grid loads photos incrementally instead of behind a full-fetch spinner.

### What this milestone explicitly does NOT do

- Modify deletion flow, paywall timing, share extension scope, threshold values, or
  ranking signal weights. Safety rules from `CLAUDE.md` apply unchanged.
- Fix any issue not in the six task items above.
- Implement swipe-triage mode, background scan, or cross-device features.
- Change `thresholds-v1.json` values unless a perf test proves it is necessary
  (TASK-X-002 protocol: ADR required if any threshold value changes).

---

## 2. Requirement Coverage Table

| Task | PRD Requirement | TDS Requirement | How Satisfied |
|---|---|---|---|
| TASK-M4-001 | REQ-024 Show removable items quickly | TDS-201 | Ingest loop split into sub-batches; clustering + emission runs after each sub-batch |
| TASK-M4-001 | REQ-125 Progressive scan results | TDS-198, TDS-199 | Preserved: `onClusterFinalized` still fires only for fully-finalized clusters |
| TASK-M4-001 | REQ-024, REQ-125 | TDS-202 | Burst-safe finalization rule: cluster emitted only when `timeWindow` gap observed AND no open burst can extend it |
| TASK-M4-001 | REQ-024 | TDS-203 | New perf assertion: first group emitted before N% of total ingest time on a multi-sub-batch fixture |
| TASK-M4-002 | REQ-047 Bucket browser with status + reclaimable | TDS-204 | `PhotoBucket` gains `scanStatus` enum; `LibraryViewModel` tracks per-bucket reclaimable estimate |
| TASK-M4-003 | REQ-118 Partial results on cancel | TDS-117, TDS-205 | `ScanViewModel.cancel()` transitions to `.partial(ScanResult)` instead of `.cancelled` when `partialResult` is non-empty |
| TASK-M4-004 | REQ-050 Pre-select likely removals where confidence sufficient | TDS-206 | `buildDuplicateGroups` gates `preCheckedIDs` on `confidenceBucket`; neutral/low emit empty `preCheckedIDs` |
| TASK-M4-004 | REQ-086 Never present probabilistic suggestion as certainty | TDS-206 | Neutral group with `keepID == nil` no longer pre-checks every member |
| TASK-M4-005 | REQ-126 Junk detection user-configurable, ON by default | TDS-208 | `UserDefaults`-backed `AppSettings.junkDetectionEnabled`; `AnalysisEngine.scan` skips junk groups when false |
| TASK-M4-006 | REQ-127 Incremental home-grid loading | TDS-209 | `LibraryViewModel.refresh()` publishes buckets incrementally as assets are fetched in pages |

---

## 3. Task Bundle Rationale

These six tasks were bundled because they are all M4 gap-closures and share no
mutual logical dependency that would require multi-milestone sequencing. Implementing
them in one milestone avoids a partial state where the engine is partially upgraded
but the UI still discards partial results (TASK-M4-003 is a safety behaviour that
should always accompany TASK-M4-001 improvements).

Within the bundle the implementation order matters:

- TASK-M4-004 is the lowest-risk change (a single guard at line 314 of
  `AnalysisEngine.swift`) and should be implemented first because it is a clean bug
  fix that existing tests can immediately validate.
- TASK-M4-001 requires the largest engine change and must be validated by a new
  performance/integration test before the remaining tasks are started.
- TASK-M4-003 modifies `ScanViewModel.cancel()` and adds a new `Phase` case, so
  it must be done alongside TASK-M4-001 to ensure the new ingest loop's cancellation
  path routes correctly.
- TASK-M4-002, TASK-M4-005, and TASK-M4-006 are independent of each other and of
  the engine changes, so they can be done in any order after M4-001.

---

## 4. Touched Files Per Task

### TASK-M4-001 (progressive ingest)

Files to modify:

| File | Change |
|---|---|
| `App/Engine/AnalysisEngine.swift` | Restructure `scan(...)` ingest loop to process in sub-batches of `StreamingConfig.ingestSubBatchSize`; sort images ascending by `creationDate`; after each sub-batch call `DuplicateClusterer.cluster` on accumulated fingerprints; emit finalizable clusters via `onClusterFinalized` using the TDS-202 burst-safe rule (see §5 for the full finalization algorithm) |
| `App/Support/AppConfig.swift` | No value changes needed; `StreamingConfig.ingestSubBatchSize` is already defined (= 200) |
| `Tests/ReclaimTests/ProgressiveScanTests.swift` | Add `testFirstGroupEmitsBeforeHalfIngestCompletes`, `testBurstClusterNotEmittedUntilBurstClosed`, `testFinalizedClustersNotReemitted`, `testTimeWindowGapTriggersEmission` |

Files to read but NOT modify:
- `DedupEngine/Sources/DedupEngine/Clustering.swift` — `DuplicateClusterer.cluster` is correct as-is; finalization gating is a caller-side concern in `AnalysisEngine`.
- `App/ViewModels/ScanViewModel.swift` — `handleClusterFinalized` and `onClusterFinalized` wiring is correct; only the engine's ingest loop changes.

### TASK-M4-002 (bucket scan-status)

Files to modify:

| File | Change |
|---|---|
| `App/Models/PhotoBucket.swift` | Add `enum BucketScanStatus: Sendable, Equatable { case notScanned, scanning, scanned }` and add `scanStatus: BucketScanStatus = .notScanned` and `reclaimableBytes: Int64? = nil` to `PhotoBucket`; update all `Bucketing` static factory methods to pass these defaults |
| `App/ViewModels/LibraryViewModel.swift` | Add `@Published private(set) var bucketScanStatus: [String: BucketScanStatus] = [:]` dict; add `func updateBucketStatus(id: String, status: BucketScanStatus, reclaimable: Int64?)` called on scan start/finish/partial; merge scan status into `buckets` computed property |
| `App/ViewModels/ScanViewModel.swift` | Accept `onBucketStatusChange: (@MainActor (String, BucketScanStatus, Int64?) -> Void)?` in init; call it at scan start (`.scanning`), finish (`.scanned`, sum of `preCheckedBytes`), and partial cancel (`.scanned`, partial sum) |
| `App/Views/BucketBrowserView.swift` | Update `BucketRow` to show scan-status badge and reclaimable figure; show "—" when `reclaimableBytes == nil` |
| `Tests/ReclaimTests/BucketScanStatusTests.swift` | New file; 4 tests (see §7) |

Note: `ScanViewModel` must NOT directly reference `LibraryViewModel` to avoid a circular
dependency. Pass the update as a `@MainActor` callback from `LibraryViewModel.makeScanViewModel`.

### TASK-M4-003 (partial results on cancel)

Files to modify:

| File | Change |
|---|---|
| `App/ViewModels/ScanViewModel.swift` | Add `.partial(ScanResult)` case to `Phase` enum; update `cancel()` to route to `.partial(partialResult)` when `!partialResult.isEmpty`, else `.cancelled` |
| `App/Views/ScanFlowView.swift` | Handle `.partial(let result)` in `ScanFlowInner.body`; render `GroupReviewView` with a top banner and "Rescan" button; existing `.cancelled` case unchanged for zero-result cancellation |
| `Tests/ReclaimTests/PartialResultTests.swift` | New file; 4 tests (see §7) |

### TASK-M4-004 (confidence-aware preselection)

Files to modify:

| File | Change |
|---|---|
| `App/Engine/AnalysisEngine.swift` | In `buildDuplicateGroups`, replace the line 314 unconditional `preChecked` computation with a `confidenceBucket`-gated version (see §5 for exact code); do NOT touch the `junkGroup(...)` path which correctly uses all-checked semantics |
| `Tests/ReclaimTests/ConfidencePreselectionTests.swift` | New file; 5 tests (see §7) |

### TASK-M4-005 (junk detection toggle)

Files to modify:

| File | Change |
|---|---|
| `App/Support/AppConfig.swift` | Add `enum AppSettings` with `static var junkDetectionEnabled: Bool` backed by injectable `UserDefaults` (default `.standard`); register default `true` |
| `App/Engine/AnalysisEngine.swift` | Add `junkDetectionEnabled: Bool = true` parameter to `scan(...)`; guard both junk-emit blocks with `if junkDetectionEnabled { ... }` |
| `App/ViewModels/ScanViewModel.swift` | Read `AppSettings.junkDetectionEnabled` at `start()` and pass to `engine.scan(...)` |
| `App/Views/SettingsView.swift` | Add `Section("Detection")` with a `Toggle` wired to `AppSettings.junkDetectionEnabled` and a privacy-note footer |
| `Tests/ReclaimTests/JunkDetectionToggleTests.swift` | New file; 4 tests (see §7) |

### TASK-M4-006 (incremental home-grid loading)

Files to modify:

| File | Change |
|---|---|
| `App/Services/PhotoLibraryService.swift` | Add `func fetchAssetsIncrementally(pageSize: Int, onPage: @escaping @Sendable ([AssetSummary]) -> Void) async` to `PhotoLibraryServicing` protocol |
| `App/Services/PhotoKitLibraryService.swift` | Implement `fetchAssetsIncrementally`: fetch `PHFetchResult`, enumerate in `pageSize` chunks, call `onPage` after each chunk |
| `Tests/ReclaimTests/Support/TestSupport.swift` | Add `fetchAssetsIncrementally` to `MockPhotoLibrary`: call `onPage(assets)` once (preserves existing single-call behaviour for all existing tests) |
| `App/ViewModels/LibraryViewModel.swift` | Refactor `refresh()` to call `fetchAssetsIncrementally(pageSize: 200) { page in ... }` with an accumulator; publish updated buckets after each page |
| `Tests/ReclaimTests/ThumbnailGridTests.swift` | Add `testLibraryViewModelPublishesBucketsIncrementally` and `testIncrementalLoadCancellable` |

---

## 5. TDS-202 Finalization Strategy and TASK-M4-004 Exact Change

### TDS-202: The burst-safe cluster finalization rule (TASK-M4-001)

#### Current state (the gap)

`AnalysisEngine.scan(...)` runs the full ingest loop (all assets fingerprinted) before
calling `DuplicateClusterer.cluster(fingerprints, ...)` once at the end. `onClusterFinalized`
fires, but only after all assets have been ingested. Users see a blank progress screen for
nearly the entire scan duration, failing TDS-201 and REQ-024.

#### Required sub-batch loop design (TDS-201)

Sort `images` ascending by `creationDate` before the loop. Process in chunks of
`StreamingConfig.ingestSubBatchSize`. After fingerprinting each chunk:

1. Run `DuplicateClusterer.cluster(fingerprintsSoFar, hammingThreshold:, timeWindow:)` on all fingerprints accumulated so far.
2. Compute the scan head date: `scanHead = fingerprintsSoFar.last?.creationDate` (ascending order).
3. For each cluster, evaluate the finalizability rule (TDS-202):
   - `maxMemberDate = max creationDate across all members of the cluster`
   - `isTimeWindowClosed = scanHead - maxMemberDate > Thresholds.timeWindow`
   - `noOpenBurst = no burstID from the cluster's members appears among assets fingerprinted within the last Thresholds.timeWindow seconds of scanHead`
   - A cluster is finalizable when `isTimeWindowClosed AND noOpenBurst`
4. For each finalizable cluster NOT yet emitted: call `buildDuplicateGroups`, then call `onClusterFinalized`. Track emitted clusters by member set (`var emittedClusterMemberSets: [Set<String>]`).
5. After the last sub-batch (final pass): all remaining non-emitted clusters are finalized and emitted unconditionally.

#### Burst-safe rule rationale

`DuplicateClusterer` links by `(hammingDistance <= threshold AND timeDelta <= timeWindow) OR sameBurst`.
A burst shot at T=0 and another at T=6s can both link to a third at T=3s even if T=0 and T=6 are
not within `timeWindow` of each other directly. If the scan head is at T=5s when the T=0/T=3 cluster
is evaluated, the T=6s burst member has not been fingerprinted yet. Emitting the T=0/T=3 cluster at
that point would violate TDS-199. The `noOpenBurst` guard prevents this.

#### Vision / featurePrinter interaction

For clusters finalized mid-ingest, Vision confirmation is skipped to avoid blocking progressive
emission with per-asset Vision calls. Vision runs in the final post-loop pass on all remaining
non-emitted clusters. This is a deliberate performance trade-off — document in ADR-M4-001.
The final `.finished` ScanResult is still fully Vision-refined. Early-emitted clusters appear
in the `.streaming` phase and are replaced by Vision-refined groups once the scan completes.

#### Sort order note

PhotoKit's `fetchAssets()` returns assets newest-first. The ingest loop must sort `images`
ascending by `creationDate` before sub-batch iteration. Add:
```swift
let sortedImages = images.sorted { $0.creationDate < $1.creationDate }
```
and use `sortedImages` in the loop. `StubThumbnailLoader` is map-based so existing tests
are order-insensitive, but this must be verified after the change.

### TASK-M4-004 exact code change (line 314 of AnalysisEngine.swift)

The TDS-206 bug: when `confidenceBucket == .neutral`, `keepID` is `nil`, so
`Set([keep].compactMap { $0 })` is empty, and the subtraction returns all member IDs —
pre-checking every member on a neutral group, violating REQ-086.

Replace at line 314:
```swift
let preChecked = Set(orderedByQuality.map(\.id)).subtracting(Set([keep].compactMap { $0 }))
```
With:
```swift
let preChecked: Set<String>
switch confidenceBucket {
case .neutral, .low:
    preChecked = []          // TDS-206: REQ-086 — never pre-check on neutral/low confidence
case .medium, .high:
    preChecked = Set(orderedByQuality.map(\.id)).subtracting(Set([keep].compactMap { $0 }))
}
```

The `junkGroup(...)` helper at line 407 uses `preCheckedIDs: Set(ordered.map(\.id))` — that
line must NOT be changed. Junk groups correctly pre-check all members by design.

---

## 6. Suggested Implementation Order

Implement strictly in this sequence. Each step must compile and pass its tests before proceeding.

1. **TASK-M4-004** — confidence-aware preselection (smallest change, validates engine test harness)
2. **TASK-M4-001** — progressive ingest (largest engine change; new ProgressiveScanTests assertions)
3. **TASK-M4-003** — partial results on cancel (completes ScanViewModel Phase changes after M4-001 stabilises)
4. **TASK-M4-002** — bucket scan-status (view + view-model; stable after ScanViewModel is settled)
5. **TASK-M4-005** — junk detection toggle (additive; independent of engine changes)
6. **TASK-M4-006** — incremental home-grid loading (independent; protocol + view-model only)
7. **Maintenance** — traceability matrix, ADRs, fixtures, TASKS.md checkboxes

---

## 7. Tests

### ConfidencePreselectionTests.swift (new — TASK-M4-004)

**File:** `Tests/ReclaimTests/ConfidencePreselectionTests.swift`

| Test name | What it verifies | Setup |
|---|---|---|
| `testNeutralGroupHasNoPreCheckedIDs` | `preCheckedIDs` is empty for `.neutral` bucket | `StubThumbnailLoader` with near-identical quality images (very low margin → neutral); assert `result.groups.first?.preCheckedIDs.isEmpty == true` |
| `testLowConfidenceGroupHasNoPreCheckedIDs` | `preCheckedIDs` empty for `.low` bucket | Quality margin between `neutralIfMarginBelow` and midpoint threshold; assert `preCheckedIDs.isEmpty` |
| `testHighConfidenceGroupPreChecksNonKeepMembers` | `.high` bucket pre-checks non-keep members only | `sharp()` image for keep asset, `flat()` for others (large quality margin); assert keep ID not in `preCheckedIDs`, all others are |
| `testNeutralGroupWithNilKeepNeverPreChecksAll` | Neutral group with `keepID == nil` must have `preCheckedIDs.count == 0`, not `== members.count` | Same near-identical quality setup; assert `preCheckedIDs.isEmpty` (this is the exact regression from TDS-206) |
| `testJunkGroupPreCheckedIDsUnaffected` | Junk group still pre-checks all members | Engine with a screenshot asset; junk group `preCheckedIDs` = all members |

### ProgressiveScanTests.swift additions (TASK-M4-001)

**File:** `Tests/ReclaimTests/ProgressiveScanTests.swift`

| Test name | What it verifies |
|---|---|
| `testFirstGroupEmitsBeforeHalfIngestCompletes` | `onClusterFinalized` fires when `StubThumbnailLoader.loadCount < totalAssets / 2`; uses a 600-asset fixture with two non-overlapping burst clusters separated by > `timeWindow` |
| `testFinalizedClustersNotReemitted` | Combined emitted groups across all `onClusterFinalized` calls contain no duplicate group IDs |
| `testBurstClusterNotEmittedUntilBurstClosed` | A cluster with burst members whose latest member is within `timeWindow` of the scan head is NOT emitted mid-ingest |
| `testTimeWindowGapTriggersEmission` | A cluster with `scanHead - latestMember > timeWindow` AND no open bursts IS emitted in the correct sub-batch pass |
| Existing tests (must pass) | `testOnClusterFinalizedFiredAtLeastOnce`, `testFinalResultMatchesSynchronousScanForSameInput`, `testEmittedGroupMembersDoNotChangeAfterEmission`, `testScanViewModelFinishedPhaseAfterStreaming`, `testScanViewModelStreamingPhaseIsReached` |

### PartialResultTests.swift (new — TASK-M4-003)

**File:** `Tests/ReclaimTests/PartialResultTests.swift`

| Test name | What it verifies |
|---|---|
| `testCancelWithPartialResultTransitionsToPartialPhase` | `phase == .partial(...)` when `cancel()` called after at least one cluster has been emitted to `partialResult` |
| `testPartialResultContainsOnlyFinalizedGroups` | Groups in `.partial` result match those emitted by `onClusterFinalized` up to the cancel point |
| `testCancelWithNoGroupsTransitionsToCancelled` | `phase == .cancelled` when no cluster was emitted before cancel (empty `partialResult`) |
| `testRescanAfterPartialStartsFreshScan` | After `.partial` phase, restarting resets `partialResult` to `.empty` and enters `.scanning(fraction: 0)` |

### BucketScanStatusTests.swift (new — TASK-M4-002)

**File:** `Tests/ReclaimTests/BucketScanStatusTests.swift`

| Test name | What it verifies |
|---|---|
| `testBucketDefaultsToNotScanned` | Fresh buckets from `Bucketing.*` have `scanStatus == .notScanned`, `reclaimableBytes == nil` |
| `testBucketTransitionsToScanningOnStart` | `LibraryViewModel.updateBucketStatus` sets `.scanning` when `ScanViewModel.start()` is called |
| `testBucketTransitionsToScannedWithReclaimable` | After scan finishes, `scanStatus == .scanned`, `reclaimableBytes` reflects sum of `preCheckedBytes` from all groups |
| `testReclaimableDistinctFromTotalBytes` | `reclaimableBytes` is less than or equal to `totalBytes` and is nil until scan completes (bucket that has not been scanned does not substitute total bytes) |

### JunkDetectionToggleTests.swift (new — TASK-M4-005)

**File:** `Tests/ReclaimTests/JunkDetectionToggleTests.swift`

| Test name | What it verifies |
|---|---|
| `testJunkGroupsProducedWhenEnabled` | `engine.scan(assets:..., junkDetectionEnabled: true)` produces screenshot/largeVideo groups for matching assets |
| `testNoJunkGroupsWhenDisabled` | `engine.scan(assets:..., junkDetectionEnabled: false)` produces zero junk groups; duplicate groups are unaffected |
| `testJunkToggleDefaultIsOn` | `AppSettings.junkDetectionEnabled` returns `true` when the key is absent from the injected `UserDefaults` |
| `testJunkPreselectionUnchangedForJunkGroupsWhenEnabled` | Junk group `preCheckedIDs` still contains all members when toggle is on (TASK-M4-004 change did not touch the junk path) |

### ThumbnailGridTests.swift additions (TASK-M4-006)

| Test name | What it verifies |
|---|---|
| `testLibraryViewModelPublishesBucketsIncrementally` | `libraryVM.$monthBuckets` emits at least 2 sink callbacks before `isLoading` becomes false; uses a 2-page `MockPhotoLibrary` (page 1: 200 assets, page 2: 200 assets) |
| `testIncrementalLoadCancellable` | Task cancellation mid-fetch results in `isLoading = false` and no crash or stuck state |

---

## 8. Risks and Mitigations

### Risk 1: Vision / featurePrinter and early cluster emission

**Problem:** If Vision is run inline per early-emitted cluster, sub-batch processing blocks
on per-asset Vision calls, negating the latency benefit. If Vision is deferred, early clusters
lack Vision refinement, creating inconsistent group quality within a single scan.

**Mitigation:** Defer Vision to the final post-loop pass for M4. Early clusters (from the
`.streaming` phase) are dHash-only. The final `.finished` ScanResult is fully Vision-refined.
Document in ADR-M4-001. If the TDS-203 perf test shows unacceptable first-group delay even
with dHash-only early clusters, re-evaluate Vision-inline as a follow-up.

### Risk 2: Ascending sort order breaks existing test expectations

**Problem:** `scan(...)` currently uses the order from `fetchAssets` (newest-first). Sorting
ascending changes which asset is processed first. Tests are `StubThumbnailLoader`-based (map-
keyed by ID, order-insensitive), but any test relying on first-encountered-cluster membership
could be affected.

**Mitigation:** After adding the ascending sort, run the full test suite immediately. Address
any order-dependent failures as they arise; they indicate a test assumption that needs
documenting.

### Risk 3: `.partial(ScanResult)` Phase addition — exhaustive switch compile errors

**Problem:** Adding a new `Phase` case produces compile errors in every exhaustive switch,
including in `ScanFlowInner.body` and any test file that switches on `Phase`.

**Mitigation:** This is intentional — the compile errors locate every call site that needs
updating. Fix all call sites in `ScanFlowView.swift` and test files before running tests.

### Risk 4: BucketScanStatus callback threading

**Problem:** `ScanViewModel.start()` creates a background `Task`. Calling
`onBucketStatusChange` from inside the Task without `await MainActor.run` would mutate
`LibraryViewModel` off the main actor.

**Mitigation:** Type the callback as `@MainActor (String, BucketScanStatus, Int64?) -> Void`
and call it only from within the `await MainActor.run` blocks already present in
`ScanViewModel.start()` and `cancel()`. Swift concurrency enforces this at compile time.

### Risk 5: Incremental bucket recomputation overhead (TASK-M4-006)

**Problem:** Calling `Bucketing.monthBuckets(from: allAccumulatedAssets)` on every page of
a 10k-asset library (50 pages) gives O(n^2/pageSize) total work.

**Mitigation:** Use a page accumulator. Maintain a local `var loaded: [AssetSummary] = []`,
append each page, call `Bucketing.*` on the growing `loaded` array. For libraries up to ~10k
assets and pageSize 200, this is 50 calls of O(10k) = acceptable. If library size or CI perf
becomes an issue, switch to an incremental dict-append approach. Document the decision in
a code comment.

### Risk 6: AppSettings global UserDefaults state bleed in tests (TASK-M4-005)

**Problem:** `AppSettings.junkDetectionEnabled` backed by `UserDefaults.standard` bleeds
between tests in the same process.

**Mitigation:** Design `AppSettings` with an injectable `UserDefaults` parameter (default
`.standard`). `JunkDetectionToggleTests` uses `UserDefaults(suiteName: UUID().uuidString)!`.
This matches the existing pattern in `Store` and `AppGroupBridgeTests`.

---

## 9. Non-Goals

- No changes to deletion flow, paywall timing, share extension scope, or threshold values.
- No changes to `QualityScore`, ranking signals, or `ConfidenceBucket.from(margin:)` logic.
- No Vision/featurePrinter changes or new ML models.
- No background scan or cross-device features.
- No iPad-specific UI optimization.
- No live analytics backend wiring (observability logger remains no-op).
- No swipe-triage or additional junk detection categories (blur, documents).
- `testSynthetic1000AssetScanCompletes` must still pass; do not worsen scan time by more
  than 10% for single-bucket (single-sub-batch) scenarios.

---

## 10. Completion Criteria

### TASK-M4-001 (progressive ingest)

- `AnalysisEngine.scan(...)` processes assets ascending by `creationDate`.
- Ingest loop sub-batched at `StreamingConfig.ingestSubBatchSize` (200).
- `onClusterFinalized` fires before all assets are ingested on a multi-sub-batch fixture.
- `testFirstGroupEmitsBeforeHalfIngestCompletes` passes.
- `testBurstClusterNotEmittedUntilBurstClosed` passes.
- `testFinalizedClustersNotReemitted` passes.
- `testFinalResultMatchesSynchronousScanForSameInput` still passes (TDS-199 determinism).

### TASK-M4-002 (bucket scan-status)

- `PhotoBucket` has `scanStatus: BucketScanStatus` and `reclaimableBytes: Int64?`.
- Fresh buckets: `scanStatus == .notScanned`, `reclaimableBytes == nil`.
- `BucketRow` renders status badge and reclaimable figure (distinct from `totalBytes`).
- All four `BucketScanStatusTests` pass.
- All existing `BucketingTests` pass (no regressions from `PhotoBucket` model change).

### TASK-M4-003 (partial results on cancel)

- `ScanViewModel.Phase` has `.partial(ScanResult)` case.
- `cancel()` routes to `.partial(partialResult)` when `!partialResult.isEmpty`.
- `ScanFlowInner` renders partial results with banner and Rescan affordance.
- All four `PartialResultTests` pass.
- `testScanViewModelFinishedPhaseAfterStreaming` still passes.

### TASK-M4-004 (confidence-aware preselection)

- `buildDuplicateGroups` returns `preCheckedIDs == []` for `.neutral` and `.low` groups.
- Non-empty `preCheckedIDs` only for `.medium` and `.high` groups (where there is a clear keep).
- Junk groups still have all members in `preCheckedIDs`.
- All five `ConfidencePreselectionTests` pass.
- All existing `ReviewSelectionTests`, `KeepOverrideTests`, `AnalysisEngineTests` pass.

### TASK-M4-005 (junk detection toggle)

- `AppSettings.junkDetectionEnabled` defaults to `true` when key is absent.
- `junkDetectionEnabled: false` causes `scan(...)` to produce zero junk groups.
- Duplicate groups unaffected by the toggle.
- `SettingsView` shows toggle in a "Detection" section.
- All four `JunkDetectionToggleTests` pass.
- `REQ-066`/`REQ-081` preserved: toggle ON behaviour is identical to pre-M4.

### TASK-M4-006 (incremental home-grid loading)

- `PhotoLibraryServicing` protocol has `fetchAssetsIncrementally(pageSize:onPage:)`.
- `MockPhotoLibrary` implements it (single-batch default preserves existing tests).
- `LibraryViewModel.refresh()` uses the incremental API.
- `testLibraryViewModelPublishesBucketsIncrementally` passes.
- All existing `ThumbnailGridTests` and `BucketingTests` pass.

### Overall milestone

- `xcodebuild test -scheme Reclaim` exits 0 (currently 143 Reclaim tests, 57 DedupEngine tests).
- `full-traceability-matrix.md` updated with TDS-201 through TDS-209 attributed to M4.
- `DECISIONS.md` contains ADR-M4-001 (Vision-skip trade-off for progressive emission).
- `fixtures/manifest.json` has entries for: confidence-preselection (neutral and high), partial-cancel-with-groups, junk-toggle-off.
- `TASKS.md` checkboxes flipped to `[x]` for all six M4 tasks.

---

## 11. Implementer Handoff

### What exists and is correct — do not touch

- `DedupEngine/Sources/DedupEngine/Clustering.swift` — `DuplicateClusterer.cluster` is correct.
  The sub-batch finalization logic is a caller-side concern in `AnalysisEngine`.
- `App/ViewModels/ReviewViewModel.swift` — correct; TASK-M4-004 change is upstream in
  `AnalysisEngine.buildDuplicateGroups`; `ReviewViewModel` consumes `preCheckedIDs` as given.
- `App/Services/ObservabilityLogger.swift` — correct; no new events needed for M4.
- `App/Services/AppGroupBridge.swift` — correct; share extension scope unchanged.
- `config/thresholds-v1.json` — do NOT modify threshold values.
- All M3 test files — must all continue to pass.
- `App/Engine/AnalysisEngine.swift` line 407: `preCheckedIDs: Set(ordered.map(\.id))` in
  `junkGroup(...)` — do NOT change; junk groups correctly pre-check all members by design.

### What must be implemented (in order)

1. **TASK-M4-004**: Edit `App/Engine/AnalysisEngine.swift` line 314. Replace unconditional
   `preChecked` with the confidence-gated `switch confidenceBucket` block (see §5).
   Write `Tests/ReclaimTests/ConfidencePreselectionTests.swift`.

2. **TASK-M4-001**: Edit `App/Engine/AnalysisEngine.swift` — add ascending sort, restructure
   ingest loop into sub-batches with TDS-202 finalization check (see §5 algorithm).
   Extend `Tests/ReclaimTests/ProgressiveScanTests.swift` with four new tests.

3. **TASK-M4-003**: Edit `App/ViewModels/ScanViewModel.swift` — add `.partial(ScanResult)`
   Phase case and update `cancel()`. Edit `App/Views/ScanFlowView.swift` to handle `.partial`.
   Write `Tests/ReclaimTests/PartialResultTests.swift`.

4. **TASK-M4-002**: Edit `App/Models/PhotoBucket.swift` (add `BucketScanStatus`, new fields),
   `App/ViewModels/LibraryViewModel.swift` (add `updateBucketStatus`),
   `App/ViewModels/ScanViewModel.swift` (add callback param), `App/Views/BucketBrowserView.swift`
   (update `BucketRow`). Write `Tests/ReclaimTests/BucketScanStatusTests.swift`.

5. **TASK-M4-005**: Edit `App/Support/AppConfig.swift` (add injectable `AppSettings`),
   `App/Engine/AnalysisEngine.swift` (add `junkDetectionEnabled` param, guard junk blocks),
   `App/ViewModels/ScanViewModel.swift` (read setting at `start()`),
   `App/Views/SettingsView.swift` (add Detection section + toggle).
   Write `Tests/ReclaimTests/JunkDetectionToggleTests.swift`.

6. **TASK-M4-006**: Edit `App/Services/PhotoLibraryService.swift` (add protocol method),
   `App/Services/PhotoKitLibraryService.swift` (implement),
   `Tests/ReclaimTests/Support/TestSupport.swift` (add to `MockPhotoLibrary`),
   `App/ViewModels/LibraryViewModel.swift` (refactor `refresh()`).
   Extend `Tests/ReclaimTests/ThumbnailGridTests.swift` with two new tests.

7. **Maintenance**: Update `full-traceability-matrix.md` (add TDS-201–TDS-209 rows, M4 owner).
   Write ADR-M4-001 in `DECISIONS.md`. Add fixture entries to `fixtures/manifest.json`.
   Flip `TASKS.md` checkboxes for all six M4 tasks.

### Key values — do not invent

- `StreamingConfig.ingestSubBatchSize = 200` (maps to `thresholds-v1.json → streaming.ingest_sub_batch_size`)
- `Thresholds.timeWindow` — used by `DuplicateClusterer` and by the TDS-202 finalization rule (same value)
- `Thresholds.neutralIfMarginBelow` — lower bound for neutral confidence bucket
- `Thresholds.confidentWinnerMargin` — threshold for high confidence bucket
- `AppConfig.appGroupID = "group.com.brijgupta.reclaim"` — unchanged
- `PresentationConfig.largeGroupCollapseThreshold = 5` — unchanged
- `AnalysisConfig.analysisBatchSize = 200` — same as `ingestSubBatchSize`

### Pre-handoff test execution

```
xcodebuild test -scheme Reclaim -destination 'platform=iOS Simulator,name=iPhone 16'
```

All tests (currently 143 Reclaim + 57 DedupEngine) must pass. Zero new warnings. No new
compile errors in any target (including the ShareExtension target).

### Handoff to review-agent

After completing all steps, write `workflow/milestone-M4.feedback.md` (self-review note).
Confirm:
- `testFirstGroupEmitsBeforeHalfIngestCompletes` passes (include measured `loadCount` at
  first emission in the feedback note).
- `testBurstClusterNotEmittedUntilBurstClosed` passes.
- `testNeutralGroupHasNoPreCheckedIDs` passes.
- `testCancelWithPartialResultTransitionsToPartialPhase` passes.
- All five new test files exist and all tests pass.
- ADR-M4-001 written in `DECISIONS.md`.
- `full-traceability-matrix.md` updated with TDS-201–TDS-209.
- `TASKS.md` checkboxes updated for all six M4 tasks.
