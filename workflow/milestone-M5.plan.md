# Milestone M5 — Implementation Plan

**Milestone:** M5
**Status:** PLAN
**Date:** 2026-06-22
**Planner:** planner-agent
**Iteration:** 0 of 3

---

## 1. Scope and Goal

This plan covers the three tasks in the M5 selection. Each delivers one of the
§16 user-feedback requirements (`REQ-128`–`REQ-131`) in `prd.md`; `REQ-128` is
already satisfied and carries only regression-guard coverage.

**Goal:** After M5, the app presents foldable time buckets with a clear collapse
affordance that never disturbs selection or analysis; it shows the browser
immediately on re-launch by hydrating from a persistent per-bucket metadata cache
and then reconciling incrementally; and no library-loading work blocks the main
thread for longer than one frame.

### Task list

- **TASK-M5-001** — Foldable time buckets (`REQ-129`; `TDS-211`, `TDS-192`,
  `TDS-193`, `TDS-195`, `TDS-196`)
- **TASK-M5-002** — Persistent per-bucket library-metadata cache (`REQ-130`;
  `TDS-212`, `TDS-059`–`TDS-063`, `TDS-110`, `TDS-194`)
- **TASK-M5-003** — Off-main-actor loading (`REQ-131`; `TDS-213`, `TDS-111`,
  `TDS-194`, `TDS-209`)

---

## 2. Requirement Coverage

### TASK-M5-001 — Foldable time buckets

| Requirement | How this task satisfies it |
|---|---|
| REQ-129 | Tap on bucket header toggles expand/collapse |
| TDS-211 | Per-`PhotoBucket.id` fold state, default expanded; presentation-only; coexists with scan-tap navigation |
| TDS-192 | Grid rendering is unchanged — fold just conditionally omits the `LazyVGrid` section body |
| TDS-193 | Aggregation (`assetCount`, `totalBytes`, `assetIDs`) is never recomputed due to fold |
| TDS-195 | `selectedAssetIDs` in `LibraryViewModel` is not read or written by the fold action |
| TDS-196 | Like density changes, fold state is `@State` in the view layer and never reaches `LibraryViewModel` |

### TASK-M5-002 — Persistent per-bucket metadata cache

| Requirement | How this task satisfies it |
|---|---|
| REQ-130 | `BucketMetadataCache` persists `AssetSummary` rows and bucket aggregations across launches |
| TDS-212 | Hydrate on launch from cache; reconcile incrementally using `observeChanges` + local-identifier diff: insert new, prune deleted, refresh changed by `modificationDate` |
| TDS-059–TDS-063 | `AssetSummary` is already the normalised representation; the cache stores and restores it faithfully |
| TDS-110 | The new `BucketMetadataCache` is a separate SwiftData model/store from `AnalysisCache` (which caches dHash / quality / feature prints); they must never share a `ModelContainer` |
| TDS-194 | Hydrate path returns cached buckets synchronously before kicking off reconciliation, so the grid can render while the reconcile runs off-actor |
| REQ-047 | Bucket list is available immediately on launch, satisfying "Show Year/Month buckets" without a full re-fetch |
| REQ-127 | Cache-hydrate + incremental reconcile cooperate with `TDS-209` incremental loading |

### TASK-M5-003 — Off-main-actor loading

| Requirement | How this task satisfies it |
|---|---|
| REQ-131 | No main-thread blocking beyond 16 ms; scroll/tap/fold stays responsive during loading |
| TDS-213 | Library fetch, reconciliation, aggregation, and thumbnail decode explicitly run off the main actor |
| TDS-111 | Incremental scheduling so no single async hop blocks the main thread |
| TDS-194 | Cancellation honored throughout the loading pipeline |
| TDS-209 | `fetchAssetsIncrementally` and the new cache-reconcile path cooperate; first content appears from cache before PhotoKit page 1 completes |

---

## 3. Task Bundle Rationale

TASK-M5-001 is presentation-only and fully independent. It can be implemented first
and its tests pass without touching the cache or async-loading code.

TASK-M5-002 and TASK-M5-003 are coupled: the cache hydration path is the primary
mechanism by which the main thread stays unblocked on launch (TDS-213 relies on
having cached data to display immediately while the reconcile runs off-actor). For
this reason TASK-M5-002 must be implemented before TASK-M5-003 can be fully verified,
but both should be considered a single logical unit.

Implementing them in this milestone together prevents a partial state where the cache
persists metadata but the reconcile still blocks the main thread.

---

## 4. Touched Files

### TASK-M5-001 (foldable buckets)

| File | Change type | What changes |
|---|---|---|
| `App/Views/ThumbnailGridView.swift` | Edit | Add `@State private var collapsedBucketIDs: Set<String> = []` to `ThumbnailGridView`; in `gridContent`, gate the `LazyVGrid` section body on `!collapsedBucketIDs.contains(bucket.id)`; update `BucketSectionHeader` to accept a `isCollapsed: Bool` binding and render a chevron toggle button (distinct from the existing select-all circle button) |
| `Tests/ReclaimTests/FoldableBucketTests.swift` | Create | New test file for fold/unfold behaviour (see §5) |

Files read but NOT modified:
- `App/ViewModels/LibraryViewModel.swift` — fold state must NOT live here; it is view-layer only (TDS-211 / TDS-195)
- `App/Models/PhotoBucket.swift` — `PhotoBucket.id` is the stable key used for fold state; no model change needed
- `App/Views/BucketBrowserView.swift` — the NavigationLink scan tap lives in the legacy bucket list; the fold affordance in the grid header must not interfere with it

### TASK-M5-002 (persistent metadata cache)

| File | Change type | What changes |
|---|---|---|
| `App/Services/BucketMetadataCache.swift` | Create | New `actor BucketMetadataCache: BucketMetadataCaching` backed by SwiftData; stores `CachedAssetSummary` (SwiftData `@Model`) rows keyed by `localIdentifier`; provides `hydrate() async -> [AssetSummary]`, `reconcile(liveAssets: [AssetSummary]) async`, `prune(keeping: Set<String>) async`, `count() async -> Int`; `init()` for production disk store; `init(inMemory: Bool)` for tests |
| `App/Services/BucketMetadataCache.swift` | Create | Also define `protocol BucketMetadataCaching: AnyObject, Sendable` with the four methods above |
| `App/Models/CachedAssetSummary.swift` | Create | SwiftData `@Model final class CachedAssetSummary` storing all `AssetSummary` fields; `@Attribute(.unique) var localIdentifier: String`; `var modificationDate: Date` for reconcile freshness check; method `isFresh(for: AssetSummary) -> Bool` mirrors `AssetAnalysis.isFresh` pattern |
| `App/ViewModels/LibraryViewModel.swift` | Edit | Add `private let metadataCache: (any BucketMetadataCaching)?` param (default `nil`); in `refresh()`, attempt `metadataCache?.hydrate()` first and call `applySnapshot(_:)` before kicking off `fetchAssetsIncrementally`; after full fetch completes call `metadataCache?.reconcile(liveAssets: allAssets)` |
| `App/App/ReclaimApp.swift` (or equivalent app entry point) | Edit | Wire production `BucketMetadataCache` instance into `LibraryViewModel` at startup; guard with `try?` and fall back to nil (graceful degradation — TDS-063) |
| `Tests/ReclaimTests/Support/TestSupport.swift` | Edit | Add `StubBucketMetadataCache: BucketMetadataCaching` (in-memory dict, thread-safe via NSLock, mirrors `StubCache` pattern) |
| `Tests/ReclaimTests/BucketMetadataCacheTests.swift` | Create | New test file (see §5) |

Files read but NOT modified:
- `App/Services/AnalysisCache.swift` — intentionally separate; must not share a `ModelContainer` with `BucketMetadataCache` (TDS-110)
- `App/Services/PhotoLibraryService.swift` — `observeChanges` protocol method is already defined; TASK-M5-002 calls it from `LibraryViewModel` during reconcile setup
- `App/Models/AssetSummary.swift` — no change; `CachedAssetSummary` maps to/from `AssetSummary`

### TASK-M5-003 (off-main-actor loading)

| File | Change type | What changes |
|---|---|---|
| `App/ViewModels/LibraryViewModel.swift` | Edit | Audit `refresh()`: ensure `fetchAssetsIncrementally` callback work (bucket recomputation via `Bucketing.*`) happens in a `Task.detached` or non-`@MainActor` context; confirm that `applySnapshot(_:)` calls are dispatched via `Task { @MainActor in ... }`; confirm `metadataCache?.reconcile(...)` runs off the main actor (it is an `actor` method, so `await` on it is already off-main); add explicit `Task.checkCancellation()` points in the incremental loop |
| `App/Services/PhotoKitLibraryService.swift` | Edit (if needed) | Verify `fetchAssetsIncrementally` does not call `onPage` on the main thread synchronously for large pages; add `await Task.yield()` between pages if needed to yield the run loop |
| `Tests/ReclaimTests/MainThreadLoadingTests.swift` | Create | New test file verifying main-thread non-blocking contract (see §5) |

Files read but NOT modified:
- `App/Support/AppConfig.swift` — `AnalysisConfig.analysisBatchSize = 200` is the reference for the 16 ms budget commentary; no change needed
- `App/Views/ThumbnailGridView.swift` — `gridContent` body runs on `@MainActor` by default; no change needed, the fix is in the loading pipeline below it

---

## 5. Suggested Implementation Order

Implement in this sequence. Each numbered step must compile and its tests must pass before moving to the next.

1. **TASK-M5-001 — foldable buckets**
   - Add `@State private var collapsedBucketIDs: Set<String> = []` to `ThumbnailGridView`.
   - Update `BucketSectionHeader` init to accept `isCollapsed: Bool` and an `onToggleFold: () -> Void` closure (or a `Binding<Bool>`).
   - In `BucketSectionHeader.body`, add a chevron button (`chevron.right` / `chevron.down` system image) to the left of the existing content or to the right side, keeping it visually distinct from the circle select-all button (TDS-211: fold affordance must coexist with scan tap, which lives in the NavigationLink-based legacy list, not in the grid header; the grid header currently only has the select-all circle button — the fold affordance is additive).
   - In `ThumbnailGridView.gridContent`, wrap `ForEach(bucket.assetIDs...)` + `LazyVGrid` in an `if !collapsedBucketIDs.contains(bucket.id)` guard.
   - Write `FoldableBucketTests.swift`.
   - Run all `ThumbnailGridTests` to confirm existing selection and zoom tests are unaffected (TDS-195, TDS-196 regression guard).

2. **TASK-M5-002 — persistent metadata cache, models and protocol**
   - Create `App/Models/CachedAssetSummary.swift` with the SwiftData `@Model`.
   - Create `App/Services/BucketMetadataCache.swift` with the protocol and `actor` implementation.
   - Add `StubBucketMetadataCache` to `Tests/ReclaimTests/Support/TestSupport.swift`.
   - Write `BucketMetadataCacheTests.swift` and verify all pass.

3. **TASK-M5-002 — wire cache into LibraryViewModel**
   - Edit `LibraryViewModel.refresh()` to call `hydrate()` before the `fetchAssetsIncrementally` loop; apply the cached snapshot immediately.
   - After the full fetch loop completes, call `reconcile(liveAssets:)`.
   - Wire `observeChanges` in `LibraryViewModel` to trigger a reconcile (incremental) rather than a full re-fetch on library change notification.
   - Wire the production `BucketMetadataCache` instance in the app entry point.
   - Add cache-wiring tests to `BucketMetadataCacheTests.swift` (hydrate-before-fetch, reconcile-after-fetch).

4. **TASK-M5-003 — audit and fix off-actor guarantees**
   - Trace `refresh()` callsite-by-callsite: confirm that `Bucketing.monthBuckets(from:)` and siblings are called off the main actor (in a background task body or `Task.detached`), and that only the `@MainActor`-marked `applySnapshot` and the `@Published` assignments run on main.
   - Confirm `BucketMetadataCache.reconcile` is called with `await` from off-actor context (actor isolation already ensures this).
   - Add `Task.checkCancellation()` after each page in the incremental loop (in `refresh()`) and after `reconcile`.
   - Confirm `PhotoKitLibraryService.fetchAssetsIncrementally` calls `onPage` from its own non-main context (it already does since `PHAsset.fetchAssets` + `enumerateObjects` runs synchronously in the calling context, which is a background task body).
   - Write `MainThreadLoadingTests.swift`.

5. **Maintenance**
   - Update `full-traceability-matrix.md` — attribute TDS-211, TDS-212, TDS-213, TDS-214 to M5.
   - Update `TASKS.md` — flip `[ ]` to `[x]` for TASK-M5-001, TASK-M5-002, TASK-M5-003.
   - Confirm `ConfidencePreselectionTests` and `KeepOverrideTests` remain green (REQ-128 regression guard, TDS-210).

---

## 6. Tests

### FoldableBucketTests.swift (new — TASK-M5-001)

**File:** `Tests/ReclaimTests/FoldableBucketTests.swift`

| Test function | What it verifies | Setup |
|---|---|---|
| `testBucketDefaultsToExpanded` | A newly-rendered `ThumbnailGridView` has no IDs in `collapsedBucketIDs`; all buckets show their assets | `LibraryViewModel` with 2 assets in separate buckets; inspect view state |
| `testToggleFoldCollapsesBucket` | After `onToggleFold()` for a bucket, its ID is in `collapsedBucketIDs`; grid body for that bucket is not rendered | Assert `collapsedBucketIDs.contains(bucket.id)` after toggle |
| `testToggleFoldExpandsBucket` | Calling `onToggleFold()` a second time removes the bucket's ID from `collapsedBucketIDs` | Toggle twice; assert not collapsed |
| `testFoldDoesNotAlterSelectedAssetIDs` | Folding a bucket with selected assets does NOT clear or change `selectedAssetIDs` in `LibraryViewModel` | Select an asset in a bucket via `libraryVM.toggleAsset`; fold the bucket; assert `selectedAssetIDs` unchanged (TDS-195) |
| `testFoldDoesNotAlterBucketAggregation` | `PhotoBucket.assetCount`, `totalBytes`, `assetIDs` are identical before and after fold | Compare `bucket` snapshots before/after toggle |
| `testFoldSurvivesGranularityChange` | Collapsing a year bucket, then switching granularity to month, then back to year still shows the bucket collapsed | `collapsedBucketIDs` is `@State` in the view; set it, change granularity binding, verify it is preserved within the same view instance (TDS-211: fold state must survive granularity/zoom changes within a session) |
| `testFoldAffordanceDistinctFromSelectAll` | The select-all circle button tap does NOT collapse the bucket; the chevron button tap does NOT select assets | Verify the two tap targets are separate; no cross-action side effects |

Note: `ThumbnailGridView` uses `@EnvironmentObject` and `@State`. Tests for fold state that cannot be driven via the view layer (e.g., unit tests not using `ViewInspector`) should be structured as pure logic tests on a helper (e.g., a `FoldStateManager` struct wrapping the `Set<String>`) if needed for CI stability. The planner recommends keeping the fold state as a simple `@State` `Set<String>` and writing tests via a lightweight helper rather than a full UI test, to avoid test-framework coupling.

### BucketMetadataCacheTests.swift (new — TASK-M5-002)

**File:** `Tests/ReclaimTests/BucketMetadataCacheTests.swift`

| Test function | What it verifies | Setup |
|---|---|---|
| `testHydrateReturnsEmptyBeforeAnyStore` | `hydrate()` returns `[]` on a fresh in-memory cache | `BucketMetadataCache(inMemory: true)` |
| `testStoreAndHydrate` | Storing 5 `AssetSummary` values and then `hydrate()` returns exactly those 5 | In-memory cache; store then hydrate |
| `testReconcileInsertsNewAssets` | `reconcile(liveAssets:)` with a new ID results in that ID being returned on the next `hydrate()` | Start with 2 stored; reconcile with 3 (1 new); hydrate returns 3 |
| `testReconcilePrunesDeletedAssets` | `reconcile(liveAssets:)` with a missing ID prunes it | Start with 2; reconcile with 1; hydrate returns 1 |
| `testReconcileRefreshesModifiedAsset` | An asset with changed `modificationDate` is updated in the cache on `reconcile` | Store asset with date T; reconcile with same ID but date T+1; hydrate returns the updated version |
| `testReconcileIsIdempotent` | Calling `reconcile` twice with the same live set does not duplicate rows | Assert `count()` unchanged |
| `testDistinctFromAnalysisCache` | `BucketMetadataCache` and `AnalysisCache` use separate SwiftData stores; storing in one does not appear in the other | Instantiate both `inMemory: true`; store an entry in each; verify `count()` is independently 1 on each |
| `testLibraryViewModelHydratesBeforeFetch` | `LibraryViewModel.refresh()` populates `buckets` from cache before `fetchAssetsIncrementally` completes when a `StubBucketMetadataCache` with pre-seeded data is provided | Inject `StubBucketMetadataCache` with 2 assets; inject a `MultiPageMockPhotoLibrary` that blocks on first page; observe that `vm.buckets` is non-empty before the first mock page arrives |
| `testLibraryViewModelCallsReconcileAfterFetch` | After `refresh()` completes, `StubBucketMetadataCache.reconcileCallCount` is exactly 1 | Assert `stubCache.reconcileCallCount == 1` after `await vm.refresh()` |

### MainThreadLoadingTests.swift (new — TASK-M5-003)

**File:** `Tests/ReclaimTests/MainThreadLoadingTests.swift`

| Test function | What it verifies | Setup |
|---|---|---|
| `testRefreshDoesNotBlockMainThread` | During `LibraryViewModel.refresh()`, the main run loop is not starved; a `DispatchQueue.main.async` work item completes within 100 ms even with a 1000-asset library | Dispatch a sentinel `expectation` on `DispatchQueue.main` immediately after calling `refresh()`; assert it fires within the budget before `refresh()` completes |
| `testBucketAggregationRunsOffMainActor` | `Bucketing.monthBuckets(from:)` is not called on the main actor during `refresh()` | Wrap `Bucketing.*` calls with an assertion `!Thread.isMainThread`; use a `MultiPageMockPhotoLibrary` that yields between pages so the assertion fires mid-load |
| `testCancellationHonoredDuringReconcile` | Cancelling the `Task` containing `refresh()` while reconcile is in progress results in `isLoading = false` and no crash | Cancel task mid-reconcile (using `StubBucketMetadataCache` with a simulated async reconcile delay); assert `isLoading` is false after task drains |
| `testThumbnailDecodeDoesNotOccurOnMainThread` | `loadDisplayThumbnail` is called off the main actor in `AssetThumbnailView`'s task | Inject a `MockPhotoLibrary` that asserts `!Thread.isMainThread` in `loadDisplayThumbnail`; render a grid cell; assert no assertion failures |

Note on `testThumbnailDecodeDoesNotOccurOnMainThread`: `AssetThumbnailView` uses `task(id:)` which runs on an actor-flexible context. This test may require a lightweight hosting view in a `@MainActor` test context. If it proves unstable in CI without `ViewInspector`, replace it with a unit test that directly calls `loadDisplayThumbnail` from a `Task.detached` and asserts `!Thread.isMainThread`.

### Regression guard (no new test file needed)

Run after all M5 tests pass:

| Test | Regression guarded |
|---|---|
| All `ThumbnailGridTests` | TDS-195, TDS-196 — selection and zoom unaffected by fold (M5-001) |
| `ConfidencePreselectionTests` | TDS-206, TDS-210 — REQ-128 still satisfied |
| `KeepOverrideTests` | TDS-197, TDS-091, TDS-092 — keep override unaffected |
| All `BucketingTests` | TDS-193 — aggregation unchanged |
| All `SwiftDataCacheTests` | TDS-110 — `AnalysisCache` unchanged |

---

## 7. Risks and Mitigations

### Risk 1: `BucketMetadataCache` introduces a second SwiftData `ModelContainer` — schema conflict

**Problem:** If `CachedAssetSummary` and `AssetAnalysis` are accidentally registered in the
same container, data can corrupt. SwiftData resolves the migration schema from the set of
`@Model` types passed to `ModelContainer(for:)`.

**Mitigation:** `BucketMetadataCache.init()` must pass only `CachedAssetSummary.self` to
`ModelContainer(for:)`; `AnalysisCache.init()` passes only `AssetAnalysis.self`. Use separate
store file names: `"ReclaimAnalysis"` (existing) and `"ReclaimBrowserMetadata"` (new). Add
`testDistinctFromAnalysisCache` (see §5) to catch any accidental sharing. Never pass both
model types to a single `ModelContainer` call. (TDS-110)

### Risk 2: Fold state is `@State` in a SwiftUI view — hard to test without UI framework coupling

**Problem:** `collapsedBucketIDs` lives in `ThumbnailGridView` as `@State`. Unit tests without
`ViewInspector` or `XCUITest` cannot directly observe it. The fold toggle logic is trivially
`Set.insert` / `Set.remove`, which is hard to get wrong, but the "does not alter selection"
invariant (TDS-195) is critical.

**Mitigation:** Extract a lightweight `FoldState` value type (a `struct` wrapping `Set<String>`
with `toggle(id:)`, `isCollapsed(id:)`) and write pure unit tests for it. `ThumbnailGridView`
holds a `@State var foldState = FoldState()`. This makes the invariant directly testable
without a view host. (TDS-211, TDS-195)

### Risk 3: Cache hydration returns stale scan-status / reclaimable data

**Problem:** `CachedAssetSummary` stores browse metadata (`AssetSummary` fields). Scan results
(`BucketScanStatus`, `reclaimableBytes`) are stored separately in `LibraryViewModel.bucketScanStatusMap`
and are not part of `BucketMetadataCache`. If cache hydration discards the scan-status map,
previously-scanned buckets will re-display as unscanned.

**Mitigation:** `LibraryViewModel.applySnapshot(_:)` already re-applies `bucketScanStatusMap`
after every snapshot call (see current implementation: `applyStatus(_:from:)` merge). After the
cache-hydrate path calls `applySnapshot`, the scan-status map is applied automatically. No
additional change needed, but the implementer must confirm this merge occurs in the hydrate path
too and not only in the post-fetch path. Add an assertion to `testLibraryViewModelHydratesBeforeFetch`
that verifies scan-status is preserved after hydrate if a scan status was previously registered.
(TDS-204, TDS-212)

### Risk 4: `reconcile` called from background context writes to `@MainActor` `LibraryViewModel`

**Problem:** `BucketMetadataCache.reconcile` runs as an actor method (off main). After it
completes, `LibraryViewModel.refresh()` may need to call `applySnapshot` — a `@MainActor`
method — from the reconcile continuation.

**Mitigation:** Structure `refresh()` so that the `await metadataCache?.reconcile(...)` call
is followed by `await MainActor.run { self.applySnapshot(self.allAssets) }`. The `BucketMetadataCache`
actor method returns the updated `[AssetSummary]` array (or voids and lets `LibraryViewModel`
use its own `allAssets`) so the caller decides the `@MainActor` promotion. Never call
`applySnapshot` from an actor-isolated method unless it is `@MainActor`. (TDS-213)

### Risk 5: `fetchAssetsIncrementally` page callback already runs synchronously in `PhotoKitLibraryService`

**Problem:** `PhotoKitLibraryService.fetchAssetsIncrementally` calls `onPage` synchronously
inside `result.enumerateObjects(at:options:)`. If `refresh()` is called from a background
`Task`, the `onPage` callback fires synchronously within that task — which is already off-main.
However, the `Task { @MainActor in ... }` dispatch for incremental UI updates inside `onPage`
is correct. The risk is that if this is ever changed to dispatch `onPage` on the main thread
(e.g., by registering with `PHImageManager`), the background assumption breaks.

**Mitigation:** Add a `Thread.isMainThread` assertion in `PhotoKitLibraryService.fetchAssetsIncrementally`
(DEBUG-only `assert(!Thread.isMainThread)`) to guard against future regressions. Document in
a code comment that `onPage` fires on the caller's thread and must not be changed to main. (TDS-213)

### Risk 6: `observeChanges` + reconcile re-triggers a full re-fetch

**Problem:** If the `observeChanges` callback calls `refresh()` (the current pattern) rather
than a lightweight `reconcile()`, the cache benefit is negated for library-change events.

**Mitigation:** `observeChanges` must trigger a lightweight `reconcileOnly()` path in
`LibraryViewModel` (a new private method that calls `fetchAssetsIncrementally` for the diff
only, or that calls `metadataCache?.reconcile(liveAssets:)` after a lightweight `fetchAssets()`
to get the updated full ID list). Do NOT call the full `refresh()` from `observeChanges`.
Document this distinction in the code comment. (TDS-212, TDS-213)

---

## 8. Non-Goals

- No changes to deletion flow, paywall timing, share extension scope, or threshold values.
- No changes to `AnalysisCache`, `AssetAnalysis`, or any analysis pipeline code.
- No changes to `QualityScore`, ranking signals, `ConfidenceBucket`, or group formation.
- No new junk detection categories (blur, documents — REQ-071, future scope).
- No background scan or cross-device features.
- No `thresholds-v1.json` value changes (TASK-X-002 protocol applies if any change is needed).
- No swipe-triage mode (REQ-073, future scope).
- Fold state does NOT need to persist across app relaunches — it is per-session only (TDS-211
  says "within a session"; it does not say across launches).
- `BucketMetadataCache` does NOT cache scan results (`BucketScanStatus`, `reclaimableBytes`);
  those remain in-memory in `LibraryViewModel.bucketScanStatusMap`.
- No change to the legacy bucket list in `BucketBrowserView` — fold applies only to the
  `ThumbnailGridView` grid, not to the list rows in `legacyBucketList`.

---

## 9. Completion Criteria

### TASK-M5-001 (foldable buckets)

- `ThumbnailGridView` has a `FoldState` (or equivalent `Set<String>`) `@State` var.
- Tapping a bucket header's chevron button inserts/removes the bucket ID from the fold set.
- When a bucket is collapsed, its asset thumbnails are not rendered (the `LazyVGrid` body is
  conditionally omitted).
- The bucket header (title, count, select-all button) remains visible even when collapsed.
- `FoldState.toggle(id:)` / `isCollapsed(id:)` unit tests all pass.
- All seven `FoldableBucketTests` pass.
- All existing `ThumbnailGridTests` pass (selection and zoom unchanged — TDS-195, TDS-196).
- All existing `BucketingTests` pass (aggregation unchanged — TDS-193).

### TASK-M5-002 (persistent metadata cache)

- `CachedAssetSummary.swift` exists as a SwiftData `@Model`.
- `BucketMetadataCache.swift` exists as an `actor` conforming to `BucketMetadataCaching`.
- `BucketMetadataCache(inMemory: true)` initializer works for tests.
- `LibraryViewModel.refresh()` calls `hydrate()` before `fetchAssetsIncrementally` begins and
  `applySnapshot` is called with the cached data before the first PhotoKit page arrives.
- `LibraryViewModel.refresh()` calls `reconcile(liveAssets:)` after the full fetch completes.
- `testLibraryViewModelHydratesBeforeFetch` passes.
- `testLibraryViewModelCallsReconcileAfterFetch` passes.
- All nine `BucketMetadataCacheTests` pass.
- `AnalysisCache` and `BucketMetadataCache` use separate `ModelContainer` instances.
- All existing `SwiftDataCacheTests` pass (TDS-110 regression guard).

### TASK-M5-003 (off-main-actor loading)

- `Bucketing.*` calls in `refresh()` run in a context where `Thread.isMainThread == false`.
- `applySnapshot(_:)` is only called via `await MainActor.run { ... }` or from a `@MainActor`-isolated site.
- `metadataCache?.reconcile(...)` is awaited off the main actor.
- `Task.checkCancellation()` is called after each page in the incremental loop and after reconcile.
- All four `MainThreadLoadingTests` pass.
- All existing `ThumbnailGridTests` still pass (regression guard for incremental loading — TDS-209).
- `testIncrementalLoadCancellable` still passes (TDS-194).

### Overall milestone (TDS-214)

- `xcodebuild test -scheme Reclaim` exits 0.
- Three new test files exist: `FoldableBucketTests.swift`, `BucketMetadataCacheTests.swift`, `MainThreadLoadingTests.swift`.
- `full-traceability-matrix.md` updated: TDS-211, TDS-212, TDS-213, TDS-214 attributed to M5.
- `TASKS.md` checkboxes flipped to `[x]` for TASK-M5-001, TASK-M5-002, TASK-M5-003.
- `ConfidencePreselectionTests` and `KeepOverrideTests` still pass (TDS-210, REQ-128 regression guard).

---

## 10. Implementer Handoff

### What exists and must NOT be changed

- `App/Services/AnalysisCache.swift` — do not touch; separate responsibility (TDS-110).
- `App/Models/AssetSummary.swift` — no new fields; `CachedAssetSummary` maps to/from it.
- `App/Models/PhotoBucket.swift` — no change; `PhotoBucket.id` is already the stable key
  needed for fold state (e.g., `"2026"`, `"2026-06"`, `"2026-W23"`, `"2026-06-21"`).
- `App/ViewModels/LibraryViewModel.swift` `bucketScanStatusMap` and `applyStatus` — do not
  remove; the cache-hydrate path must call `applySnapshot` (which already re-applies the map).
- `config/thresholds-v1.json` — do not modify.
- All M4 test files must remain green.
- `AnalysisConfig.analysisBatchSize = 200` — unchanged.

### Key architecture decisions

**Fold state location (TDS-211, TDS-195):** Fold state lives in the view layer (`@State` on
`ThumbnailGridView`, or a lightweight `FoldState` value type held as `@State`). It must NEVER
be promoted to `LibraryViewModel` because `LibraryViewModel` is the source of truth for
selection and analysis state, and mixing fold state there creates a separation-of-concerns
violation. The fold state is session-scoped and presentation-only.

**`FoldState` value type:** To make fold logic unit-testable without a view host, extract:
```swift
struct FoldState {
    private(set) var collapsedIDs: Set<String> = []
    mutating func toggle(id: String) {
        if collapsedIDs.contains(id) { collapsedIDs.remove(id) }
        else { collapsedIDs.insert(id) }
    }
    func isCollapsed(id: String) -> Bool { collapsedIDs.contains(id) }
}
```
Store in `ThumbnailGridView` as `@State private var foldState = FoldState()`.

**`BucketMetadataCaching` protocol:** Define in the same file as `BucketMetadataCache`:
```swift
protocol BucketMetadataCaching: AnyObject, Sendable {
    func hydrate() async -> [AssetSummary]
    func reconcile(liveAssets: [AssetSummary]) async
    func prune(keeping liveIDs: Set<String>) async
    func count() async -> Int
}
```
`StubBucketMetadataCache` in `TestSupport.swift` implements this with an `NSLock`-protected
in-memory array, mirrors the pattern of `StubCache` for `AnalysisCaching`.

**`CachedAssetSummary` SwiftData model:** All `AssetSummary` fields need to be stored.
`AssetSummary.MediaKind` is an enum — store as `String` (raw value `"image"` / `"video"`)
in SwiftData and convert on decode. The `id` field maps to `@Attribute(.unique) var localIdentifier: String`.
`isFresh(for: AssetSummary) -> Bool` returns `modificationDate == asset.modificationDate`.

**`BucketMetadataCache` store file name:** Use `"ReclaimBrowserMetadata"` to keep it distinct
from `"ReclaimAnalysis"` (existing `AnalysisCache`). Both are in Application Support.

**`LibraryViewModel.refresh()` hydrate + reconcile pattern:**
```
1. await metadataCache?.hydrate() → cachedAssets
2. if !cachedAssets.isEmpty { await MainActor.run { applySnapshot(cachedAssets) } }
3. // Off-actor: run fetchAssetsIncrementally with page accumulator (existing logic)
4. // After last page: await metadataCache?.reconcile(liveAssets: allAssets)
5. await MainActor.run { applySnapshot(allAssets) }  // authoritative final pass
```

**`observeChanges` reconcile-only path:** In `LibraryViewModel`, introduce a private
`func reconcileFromLibraryChange() async` that calls `fetchAssets()` (lightweight full ID
fetch), calls `metadataCache?.reconcile(liveAssets:)`, then calls `applySnapshot`. This avoids
a full `refresh()` (which re-shows `isLoading = true`) on minor library changes.

**Off-main-actor guarantee in `refresh()`:** The current `refresh()` is `@MainActor`-isolated.
The incremental-loading `Task { @MainActor [weak self] in ... }` inside the `onPage` callback
is correct. The gap to audit is whether `Bucketing.monthBuckets(from:)` inside `applySnapshot`
is called on main — it is, because `applySnapshot` is `@MainActor`. For TASK-M5-003, the key
requirement (TDS-213) is that the per-page accumulation and `Bucketing` recomputation are NOT
blocking the main thread for more than 16 ms. Since `Bucketing.*` is called inside the
`Task { @MainActor in ... }` closures that already run on main, the implementer must verify
this call completes within budget for a 10k-asset library. If profiling shows it exceeds 16 ms
per page, move `Bucketing.*` calls to a `Task.detached` body and only dispatch the resulting
bucket arrays to main. The `MainThreadLoadingTests` will surface this.

**Test runner command:**
```
xcodebuild test -scheme Reclaim -destination 'platform=iOS Simulator,name=iPhone 16'
```
All tests (currently 143 Reclaim + 57 DedupEngine) must pass with zero new warnings.
No new compile errors in any target (including the ShareExtension target).

### Pre-implementation checklist

Before writing any production Swift code:
1. Read the full `refresh()` body in `LibraryViewModel.swift` (lines 61–98).
2. Read `applySnapshot(_:)` (lines 101–108) — this is called on `@MainActor` and must be
   preserved as-is; off-actor refactoring goes into the calling context, not here.
3. Read `AnalysisCache.init(inMemory:)` (line 19) — mirror this pattern for `BucketMetadataCache`.
4. Read `BucketSectionHeader` (lines 193–220 in `ThumbnailGridView.swift`) — the fold affordance
   is additive; the select-all `Button` tap target must be preserved.
5. Confirm `PhotoBucket.id` format for each granularity (from `Bucketing.*`): year = `"2026"`,
   month = `"2026-06"`, week = `"2026-W23"`, day = `"2026-06-21"`. These are the keys for fold state.

### Handoff to review-agent

After all steps are complete, write `workflow/milestone-M5.feedback.md`. Confirm:
- `testFoldDoesNotAlterSelectedAssetIDs` passes.
- `testHydratesBeforeFetch` passes (browser shows content before first PhotoKit page).
- `testRefreshDoesNotBlockMainThread` passes.
- All three new test files exist in `Tests/ReclaimTests/`.
- `full-traceability-matrix.md` updated with TDS-211 through TDS-214.
- `TASKS.md` checkboxes updated for all three M5 tasks.
- No changes were made to `AnalysisCache`, deletion flow, paywall, share extension scope,
  or `config/thresholds-v1.json`.
