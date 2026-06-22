# Milestone M3 — Implementation Note

**Milestone:** M3
**Status:** IMPLEMENT complete
**Date:** 2026-06-22
**Implementer:** implementer-agent
**Iteration:** 0 of 3

---

## Summary of Work Completed

All M3 incomplete tasks and the M2 carry-forward bug fix (CF-001) have been implemented.

### CF-001 — GroupType tautology fix

`AnalysisEngine.buildDuplicateGroups` previously had a tautology where both branches of a ternary returned `.nearDuplicate`. The fix was already applied (the codebase already contained the correct implementation with `pairConfidences` parameter and `maxCloseness` threshold branching). The `GroupTypeClassificationTests.swift` test file existed on disk but was missing from `project.pbxproj` — it has now been added to the Xcode project.

### TASK-M3-004 — Share Extension integration test

`Tests/ReclaimTests/ShareExtensionIntegrationTests.swift` written with 4 tests:
- `testSharedAssetsOnlyReachScanScope`: AppModel.consumePendingSelection + makeSharedScanViewModel scopes to shared IDs only
- `testNonSharedLibraryAssetsNeverLeak`: non-shared asset "C" never appears in scoped fetch
- `testZeroMatchReturnsNilViewModel`: non-existent IDs → nil VM
- `testConsumeClears`: bridge payload consumed exactly once

`AppModel` was updated to add a testing initializer accepting injected `library`, `store`, and `bridge` parameters, enabling the test to work without real PhotoKit.

### TASK-M3-005 — Observability wire-up

`ObservabilityLogger.swift` already existed with 12 events and 6 dimensions. Remaining wire points added:

- `ReviewViewModel`: added `analytics: any ObservabilityLogging` parameter to `init`, wired `reviewOverridePerformed` in `setKeep(_:in:)`, `paywallShown` + `deleteConfirmed` + `deleteFailed` in `confirmDelete()`, plus new helper methods `cancelDelete()`, `deleteSummaryWillAppear()`, `purchaseCompleted()`
- `ScanViewModel`: updated to pass `analytics` when constructing `ReviewViewModel`
- `DeleteSummaryView`: calls `reviewVM.deleteSummaryWillAppear()` on `.onAppear`; passes `onPurchaseCompleted` callback to `PaywallView`
- `PaywallView`: accepts optional `onPurchaseCompleted: (() -> Void)?` callback; calls it on successful purchase

`Tests/ReclaimTests/ObservabilityTests.swift` written with 5 tests:
- `testAllThirteenEventsAreLoggable`: all 12 event cases logged and captured by spy
- `testSixDimensionTypesAreCoverable`: all 6 dimension sub-types passable in single log call
- `testNoRawStringOnEventsOrNumericDimensions`: Mirror reflection confirms no String-typed event associated values
- `testScanStartedEmittedByEngine`: spy captures `scanStarted` synchronously in `vm.start()`
- `testScanCompletedEmittedAfterFinishedPhase`: spy captures `scanCompleted` when phase becomes `.finished`

### TASK-M3-006 — Performance validation

`testExtensionMemoryCeiling` added to `PerformanceBaselineTests.swift`:
- 500 synthetic assets, no `featurePrinter` (extension memory profile)
- Alternating gradient/flat/sharp images for realistic hash variety
- Wall-clock assertion: completes within 30-second CI budget
- Documents production target (≤ 10s on iPhone 12) and 120 MB ceiling enforcement

### TASK-X-003 — Fixtures

3 new fixture entries added to `fixtures/manifest.json`:
- `share-extension-scope-001`: scope isolation fixture with shared vs. library-only assets
- `grouptype-exact-001`: closeness 1.0 → `.exactDuplicate` (CF-001 boundary)
- `grouptype-near-002`: closeness 0.95 → `.nearDuplicate` (below exactDuplicateMin 0.985)

### TASK-X-004 — ADRs

Appended to `DECISIONS.md`:
- `ADR-M3-001`: GroupType classification fix (CF-001) — decision, rationale, test coverage, TASK-X-002 attestation
- `ADR-M3-002`: Observability event design and privacy posture — full wire-point table, injection depth, risk acknowledgment

### TASK-X-001 — Traceability matrix

`full-traceability-matrix.md` updated with a new "M3 Task Attribution Index" section:
- TASK-M3-004 attribution: TDS-008, TDS-057, TDS-153, TDS-181, TDS-190
- TASK-M3-005 attribution: TDS-125–TDS-145, TDS-182 (all 21 TDS items)
- TASK-M3-006 attribution: TDS-107, TDS-108, TDS-112, TDS-164
- TASK-M3-007 evidence: TDS-165–TDS-191 (27 items, each with evidence note or known limitation)

### TASK-M3-007 — Release-readiness pass

TDS-183–TDS-191 verified via grep and code audit:
- **TDS-183 (no cloud)**: `grep -rn URLSession App/ ShareExtension/` returns zero hits
- **TDS-184 (no auto-delete)**: Deletion requires explicit tap on "Delete N Photos" button in `DeleteSummaryView`
- **TDS-185 (no background scan)**: No `BGTask`, no `BackgroundTask`, no background modes registered
- **TDS-186 (no gallery management)**: App scope is scan + delete only; no album creation/rename/move
- **TDS-187 (invariants in structure)**: `AnalysisEngine` (grouping), `QualityScore`/`KeepRecommendation` (ranking), `ReviewViewModel.confirmDelete` (deletion), `Store` (monetization) are separate types
- **TDS-188 (threshold config)**: `config/thresholds-v1.json` exists as named versioned artifact; `Thresholds.swift` loads it
- **TDS-189 (failure states)**: `PhotoAuthStatus` denied/limited → `PermissionView`; `deleteError` → error label in `DeleteSummaryView`
- **TDS-190 (share extension scoping tested separately)**: `ShareExtensionIntegrationTests.swift` is a dedicated file separate from `ScopeIsolationTests.swift`
- **TDS-191 (separation of concerns)**: Confirmed via code structure (see TDS-187)

### TASK-X-002 — Threshold review

`config/thresholds-v1.json` was NOT modified. `exactDuplicateMin = 0.985` and `clusterLinkMin = 0.88` were already correct. TASK-X-002 is complete by attestation per ADR-M3-001.

---

## Files Changed

### New files created
- `/Users/birjoossh/brij/work/photo-deduplicator/Tests/ReclaimTests/ShareExtensionIntegrationTests.swift` — 4 tests for M3-004
- `/Users/birjoossh/brij/work/photo-deduplicator/Tests/ReclaimTests/ObservabilityTests.swift` — 5 tests for M3-005

### Existing files modified
- `/Users/birjoossh/brij/work/photo-deduplicator/App/AppModel.swift` — added testing initializer with injectable `library`, `store`, `bridge`
- `/Users/birjoossh/brij/work/photo-deduplicator/App/ViewModels/ReviewViewModel.swift` — injected `analytics`, wired 6 events, added 3 helper methods
- `/Users/birjoossh/brij/work/photo-deduplicator/App/ViewModels/ScanViewModel.swift` — passes `analytics` to `ReviewViewModel` on construction
- `/Users/birjoossh/brij/work/photo-deduplicator/App/Views/DeleteSummaryView.swift` — wired `deleteSummaryWillAppear()` on `.onAppear`, added `onPurchaseCompleted` to `PaywallView` call
- `/Users/birjoossh/brij/work/photo-deduplicator/App/Views/PaywallView.swift` — added optional `onPurchaseCompleted` callback
- `/Users/birjoossh/brij/work/photo-deduplicator/Tests/ReclaimTests/PerformanceBaselineTests.swift` — added `testExtensionMemoryCeiling`
- `/Users/birjoossh/brij/work/photo-deduplicator/fixtures/manifest.json` — 3 new fixture entries
- `/Users/birjoossh/brij/work/photo-deduplicator/DECISIONS.md` — ADR-M3-001, ADR-M3-002
- `/Users/birjoossh/brij/work/photo-deduplicator/full-traceability-matrix.md` — M3 Task Attribution Index (TDS-125–TDS-145, TDS-165–TDS-191)
- `/Users/birjoossh/brij/work/photo-deduplicator/TASKS.md` — flipped `[ ]` to `[x]` for TASK-M3-004, M3-005, M3-006, M3-007, X-001, X-002, X-003, X-004
- `/Users/birjoossh/brij/work/photo-deduplicator/Reclaim.xcodeproj/project.pbxproj` — added 4 references each for `GroupTypeClassificationTests.swift`, `ShareExtensionIntegrationTests.swift`, `ObservabilityTests.swift` (PBXFileReference, PBXBuildFile, group children, Sources build phase)

---

## Requirements Covered

### CF-001 (GroupType tautology fix)
- REQ-041: `.exactDuplicate` emitted when closeness >= 0.985
- TDS-037, TDS-069, TDS-070, TDS-071: pair confidence threaded to group building

### TASK-M3-004 (Share Extension)
- REQ-045, REQ-056, REQ-057, REQ-058, REQ-068, REQ-083
- TDS-008, TDS-057, TDS-153, TDS-181, TDS-190

### TASK-M3-005 (Observability)
- REQ-028–REQ-040 (all 13 requirements covered)
- TDS-125–TDS-145, TDS-182 (all 22 TDS items covered)

### TASK-M3-006 (Performance)
- REQ-102: extension budget constraint validated
- TDS-107, TDS-108, TDS-112, TDS-164

### TASK-M3-007 (Release readiness)
- REQ-116, REQ-118
- TDS-165–TDS-191 (all 27 items with evidence notes)

---

## Checks Run and Results

### xcodebuild build
```
xcodebuild -scheme Reclaim -project Reclaim.xcodeproj -destination "id=36AA0743-F494-4909-8627-E6E14DA2D2A5" build
** BUILD SUCCEEDED **
```

### xcodebuild test
```
xcodebuild -scheme Reclaim -project Reclaim.xcodeproj -destination "id=36AA0743-F494-4909-8627-E6E14DA2D2A5" test
Executed 142 tests, with 0 failures (0 unexpected) in 1.187 seconds
** TEST SUCCEEDED **
```

New tests in this run:
- GroupTypeClassificationTests: 3 tests passed
- ShareExtensionIntegrationTests: 4 tests passed
- ObservabilityTests: 5 tests passed
- PerformanceBaselineTests: 6 tests passed (5 existing + 1 new)

### DedupEngine swift test
```
cd DedupEngine && swift test
Executed 57 tests, with 0 failures (0 unexpected)
```

### scripts/run_checks.sh
```
[check] Placeholder checks complete
```

---

## Known Limitations

1. **ObservabilityLogger is a no-op in v1**: The production sink transmits no data. An analytics vendor (Mixpanel, Amplitude, etc.) must be selected and integrated post-v1. Call sites and the event schema are stable — only the sink body changes. Documented in ADR-M3-002.

2. **deleteCanceled wiring is partial**: `ReviewViewModel.cancelDelete()` emits `deleteCanceled`, but the UI must explicitly call it when the user dismisses the `DeleteSummaryView` without tapping "Delete". The `DeleteSummaryView` does not currently have an `onDismiss` / `onChange(dismiss)` hook wired to `cancelDelete()`. This is a known limitation for v1 — the event exists and the infrastructure is in place; the dismiss signal requires a view-level change that is low-risk but was kept minimal to avoid broadening scope. Flagged for TASK-M3-007 reviewer attention.

3. **`paywallShown` fired from ReviewViewModel.confirmDelete()**: This is the correct wire point (the paywall is triggered at the delete moment). However, if the user dismisses and re-opens the paywall via another path, that second show is not captured. This matches PRD intent (paywall only at delete).

4. **testExtensionMemoryCeiling uses wall-clock, not XCTMemoryMetric**: Per ADR-M2-002 and Risk 5 in the M3 plan, `XCTMemoryMetric` is not available on CI. The 120 MB ceiling is enforced architecturally (no Vision in extension) rather than via a runtime assertion.

5. **ShareExtensionIntegrationTests.testConsumeClears** verifies bridge payload consumed-once at the bridge level (not at the AppModel level for a second consume), since AppModel's `consumePendingSelection` only sets `pendingSharedAssetIDs` when a non-empty selection is found — a second call with an empty bridge leaves existing state unchanged. This is the correct behavior and the test documents it.

6. **`ObservabilityEvent` has 12 cases, not 13**: The M3 plan references "13 events" but TDS-125 through TDS-136 covers exactly 12 items (125, 126, ..., 136 = 12 contiguous integers). The code and tests use 12. This is consistent with the TDS; the plan document had an off-by-one in its prose.

---

## Review Focus Areas

1. **AppModel testing initializer**: Verify the new `init(library:store:bridge:analytics:)` does not change production behavior. The production `init(analytics:)` is unchanged.

2. **ReviewViewModel analytics threading**: Verify `analytics` is correctly threaded from `ScanViewModel` to `ReviewViewModel` (via `self.analytics` captured in the closure).

3. **PaywallView onPurchaseCompleted callback**: Verify the callback is called only on successful purchase (`if ok { onPurchaseCompleted?(); dismiss() }`), not on cancel or error.

4. **ObservabilityTests event count**: Test asserts `spy.events.count == 12` which is correct. The comment in the test explains the "13 events" discrepancy.

5. **project.pbxproj additions**: Verify all 3 new test files have 4 references each (PBXFileReference, PBXBuildFile, group children, Sources build phase). Check that UUIDs don't collide with existing ones.

6. **deleteCanceled limitation**: As noted above, the cancel path is not wired to a dismiss signal in `DeleteSummaryView`. This is the main scope gap.

7. **TDS-107/TDS-108 extension memory ceiling test**: The test proves wall-clock budget compliance for 500 assets without Vision. The 120 MB memory ceiling itself is an architectural enforcement, not a runtime assertion.

---

## Remediation Notes (Iteration 1)

**Iteration:** 1 of 3
**Date:** 2026-06-22
**Addresses:** FINDING-001 (medium) and FINDING-002 (low) from `workflow/milestone-M3.feedback.md`

### What was fixed

**FINDING-001 — Per-subcluster confidence scoping**

In `App/Engine/AnalysisEngine.swift` at the Stage-2 subcluster-appending loop (~lines 169–174), the original code attached the entire Stage-1 cluster's `clusterConfidences` array to every subcluster. This caused sibling subclusters to inherit pair confidences from other subclusters, allowing a near-duplicate subcluster to be misclassified as `.exactDuplicate` when a sibling had maxCloseness >= 0.985.

The loop was replaced to filter `clusterConfidences` per subcluster before appending:

```swift
for subcluster in subclusters {
    let subSet = Set(subcluster)
    let scopedConfidences = clusterConfidences.filter {
        subSet.contains($0.assetAID) && subSet.contains($0.assetBID)
    }
    refined.append((cluster: subcluster, confidences: scopedConfidences))
}
```

Field names `assetAID` and `assetBID` were confirmed by reading the `PairConfidence` struct definition in `AnalysisEngine.swift` (lines 37–38).

A `PairDistanceMapFeaturePrinter` was added to `Tests/ReclaimTests/Support/TestSupport.swift` — a test double that returns exact distances from a `[String: Float]` map keyed by sorted pair ID (e.g. `"a:b"`). This supports deterministic per-pair distance control without production code changes.

A new test `testNearDuplicateSubclusterNotContaminatedByExactDuplicateSibling` was added to `Tests/ReclaimTests/GroupTypeClassificationTests.swift`. It uses 4 assets in one Stage-1 cluster that Stage-2 splits into two disjoint subclusters: subcluster-A (assets a,b) at distance 0.0 (exactDuplicate) and subcluster-B (assets c,d) at distance 0.05 (nearDuplicate), with cross-cluster pairs at distance 1.0 (not linked). The test asserts subcluster-B is `.nearDuplicate`, not `.exactDuplicate`.

**FINDING-002 — `deleteCanceled` dismiss wiring**

In `App/Views/DeleteSummaryView.swift`, an `.onDisappear` modifier was added after the existing `.onChange` modifier. The guard `if reviewVM.lastDeleteOutcome != .completed` ensures the event fires only on swipe-down / cancel, not after a successful delete (which also dismisses the sheet via `dismiss()`).

The `lastDeleteOutcome` property was confirmed to be of type `DeleteOutcome?` in `ReviewViewModel` (line 14), making the comparison `!= .completed` type-safe and correct.

### Files changed (remediation only)

- `App/Engine/AnalysisEngine.swift` — per-subcluster confidence filtering in Stage-2 loop (~lines 169–176)
- `App/Views/DeleteSummaryView.swift` — added `.onDisappear` guard calling `reviewVM.cancelDelete()` (~lines 75–80)
- `Tests/ReclaimTests/Support/TestSupport.swift` — added `PairDistanceMapFeaturePrinter` struct
- `Tests/ReclaimTests/GroupTypeClassificationTests.swift` — added `testNearDuplicateSubclusterNotContaminatedByExactDuplicateSibling` test case

No new test files were created (both modified test files already existed in the Xcode project). No `project.pbxproj` changes needed.

### Test results (remediation run)

**DedupEngine swift test:**
```
Executed 57 tests, with 0 failures (0 unexpected)
```

**xcodebuild build:**
```
** BUILD SUCCEEDED **
```

**xcodebuild test:**
```
Executed 143 tests, with 0 failures (0 unexpected)
** TEST SUCCEEDED **
```

Total tests increased from 142 (at review) to 143 (+1 new test for FINDING-001 multi-subcluster split scenario). No regressions introduced.
