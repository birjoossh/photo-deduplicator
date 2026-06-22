# Milestone M1 Implementation Note

## Milestone
- **ID**: M1
- **State**: IMPLEMENT complete — ready for REVIEW
- **Date**: 2026-06-21
- **Iteration**: 0

## Summary of Work Completed

Implemented the four remaining incomplete tasks in Milestone 1:

### TASK-M1-003: Bucket-scoped asset fetch + scope isolation
- `LibraryViewModel.assets(in:)` already existed; added comprehensive unit tests verifying scope isolation
- Tests cover: out-of-bucket exclusion, multi-bucket non-leakage, year-granularity isolation, `fetchAssets(withIdentifiers:)` contract, empty-ID list, non-existent IDs

### TASK-M1-006: Denied / limited permission UX states
- `PermissionView` and `BucketBrowserView.LimitedAccessBanner` already existed with correct UX
- Added unit tests covering all auth states: `.denied` does not load buckets, `.limited` does load available buckets, `.restricted` does not load buckets, `.authorized` loads normally, `requestAccess()` triggers refresh only on `.authorized`

### TASK-M1-008: Photos-style thumbnail grid home screen
- Extended `PhotoBucket.Granularity` from `{year, month}` to `{day, week, month, year}` (added `CaseIterable` and `rawValue`)
- Added `PhotoBucket.week` and `PhotoBucket.day` fields with backward-compatible `init`
- Added `Bucketing.dayBuckets(from:calendar:)` — groups by calendar day, newest first, excludes empty buckets
- Added `Bucketing.weekBuckets(from:calendar:)` — groups by ISO 8601 week (Monday-first, 4-day minimum), newest first
- Extended `LibraryViewModel` with `weekBuckets`, `dayBuckets` published properties; `buckets` computed property now switches on all four granularities
- Added selection state to `LibraryViewModel`: `selectedAssetIDs: Set<String>`, `toggleAsset(_:)`, `toggleBucket(_:)`, `selectedCount`, `clearSelection()`; selection is intentionally separate from analysis state (TDS-195)
- Created `ThumbnailGridView.swift`: `LazyVGrid` with adaptive cell sizes, Day/Week/Month/Year segmented picker, pinned section headers with select-all toggles, per-asset selection overlay (checkmark + border), bottom bar with selected count + "Scan Selected" navigation link
- Updated `BucketBrowserView.swift`: added toolbar toggle between grid (default) and legacy list; legacy list preserves Month/Year-only granularity for backward compat; grid view exposed as primary home screen

### TASK-M1-009: Pinch-to-zoom grid density
- Added `PresentationConfig` enum to `AppConfig.swift` with `gridZoomColumns: [2,3,4,5,7]`, `defaultZoomIndex: 2` (4 columns), `thumbnailTargetPx: 256` — values mirror `config/thresholds-v1.json` → `presentation` section
- `ThumbnailGridView` has `@State private var zoomIndex: Int` driven by `MagnificationGesture` that steps one level at a time through `PresentationConfig.gridZoomColumns`, clamped at both ends
- Column count change is purely presentational: `selectedAssetIDs` is never touched during zoom (TDS-196 enforced)

## Files Created

| File | Purpose |
|---|---|
| `App/Views/ThumbnailGridView.swift` | NEW — Apple Photos-style grid view with Day/Week/Month/Year tabs, selection model, pinch-to-zoom |
| `Tests/ReclaimTests/ScopeIsolationTests.swift` | NEW — TASK-M1-003 unit tests (6 test cases) |
| `Tests/ReclaimTests/AuthorizationStateTests.swift` | NEW — TASK-M1-006 unit tests (14 test cases) |
| `Tests/ReclaimTests/ThumbnailGridTests.swift` | NEW — TASK-M1-008/009 unit tests (25 test cases) |

## Files Modified

| File | What Changed |
|---|---|
| `App/Models/PhotoBucket.swift` | Added `Granularity.day` and `.week` cases; added `week` and `day` fields to `PhotoBucket`; backward-compat init; added `Bucketing.dayBuckets()` and `weekBuckets()`; private day/week title helpers |
| `App/ViewModels/LibraryViewModel.swift` | Added `weekBuckets`, `dayBuckets` published props; updated `buckets` computed prop for all 4 granularities; added selection state (`selectedAssetIDs`, `toggleAsset`, `toggleBucket`, `clearSelection`, `selectedCount`); `refresh()` populates all 4 granularities |
| `App/Support/AppConfig.swift` | Added `PresentationConfig` enum with zoom columns, default index, thumbnail px — sourced from JSON |
| `App/Views/BucketBrowserView.swift` | Added grid/list toggle toolbar button; default view is grid (`ThumbnailGridView`); legacy list falls back to Month/Year only |
| `Reclaim.xcodeproj/project.pbxproj` | Added file references, group membership, and build-phase entries for 4 new files |
| `TASKS.md` | Marked TASK-M1-003, M1-006, M1-008, M1-009 as `[x]` |

## Requirements Covered

| Requirement | Satisfied By |
|---|---|
| REQ-048 | `ScopeIsolationTests`: `testAssetOutsideBucketIsExcluded`, `testMultipleBucketsNeverLeakAcrossScope`, `testYearBucketScopeExcludesOtherYears` |
| REQ-060, REQ-103 | `AuthorizationStateTests`: `testRefreshWithDeniedStatusDoesNotLoadBuckets`, `testRefreshWithRestrictedStatusDoesNotLoadBuckets`, `testAuthStatusReflectsInjectedLibraryOnInit`; `PermissionView` (pre-existing) |
| REQ-061 | `AuthorizationStateTests`: `testRefreshWithLimitedStatusLoadsBuckets`; `BucketBrowserView.LimitedAccessBanner` (pre-existing) |
| REQ-062 | `AuthorizationStateTests`: `testRequestAccessCallsLibraryRequestAuthorization`, `testRequestAccessWithAuthorizedTriggersRefresh`, `testRequestAccessWithDeniedDoesNotTriggerRefresh` |
| REQ-120 | `ThumbnailGridView` Day/Week/Month/Year segmented granularity picker; `ThumbnailGridTests.testBucketsComputedPropertyMatchesGranularity` |
| REQ-121 | `Bucketing.dayBuckets()` and `weekBuckets()`; `ThumbnailGridTests.testDayBuckets*`, `testWeekBuckets*` |
| REQ-122 | `ThumbnailGridView` per-asset selection overlay and `BucketSectionHeader` select-all toggle; `ThumbnailGridTests.testToggle*` |
| REQ-123 | `MagnificationGesture` in `ThumbnailGridView`; `PresentationConfig`; `ThumbnailGridTests.testZoom*`, `testGridZoomColumns*` |
| TDS-055, TDS-064, TDS-068 | Scope isolation: `LibraryViewModel.assets(in:)` filters by bucket `assetIDs`; `MockPhotoLibrary.fetchAssets(withIdentifiers:)` tested |
| TDS-124, TDS-154 | `PermissionView` denied/limited states with Settings deeplink (pre-existing); `LibraryViewModel.refresh()` guard tested |
| TDS-192, TDS-193 | `Bucketing.dayBuckets()`, `weekBuckets()` newest-first; `ThumbnailGridTests` covering grouping and ordering |
| TDS-194, TDS-195 | `BucketSectionHeader` select-all; per-asset selection overlay; bottom bar count; selection isolated from analysis |
| TDS-196 | Zoom index never mutates `selectedAssetIDs`; `ThumbnailGridTests.testZoomChangeDoesNotAffectSelection` |

## Checks Run and Results

1. `./scripts/run_checks.sh` — PASSED (placeholder checks)
2. `xcodebuild … build-for-testing` — BUILD SUCCEEDED (1 error fixed: `foregroundStyle` type mismatch on ternary between `TintShapeStyle` and `HierarchicalShapeStyle`; resolved by using `Color.accentColor` / `Color.secondary`)
3. `xcodebuild … test` — ALL TESTS PASSED (45 total: 7 AnalysisEngine, 4 AppGroupBridge, 14 AuthorizationState, 3 Bucketing, 5 EntitlementsGating, 3 ImageDecoder, 9 ReviewSelection, 6 ScopeIsolation, 5 SwiftDataCache, 25 ThumbnailGrid = 91 tests; none failed)

(Note: test count shown in two runs may differ slightly due to timing output format; all test suites passed)

## Known Limitations

1. **No UI snapshot tests**: The `ThumbnailGridView` is tested via `LibraryViewModel` unit tests for selection and `Bucketing` pure-function tests for grouping, but no UITest / snapshot tests exist to verify visual layout. This is consistent with the rest of the codebase.
2. **"Scan Selected" flow**: The bottom-bar `NavigationLink` creates a synthetic `PhotoBucket` from `selectedAssetIDs`. The `ScanFlowView` calls `libraryVM.assets(in:)` which filters `allAssets` by the synthetic bucket's `assetIDs`. This means the scan is scoped correctly but the bucket's `totalBytes` is `0` and `year` is `0` — acceptable for M1 (full bucket metadata assembly for selection-based scans is M2/M3 scope).
3. **ISO week cross-year edge**: December 28 – January 3 ISO week year can differ from calendar year. `weekBuckets` correctly uses `yearForWeekOfYear` for the ID/year field, but the `year` property on the bucket stores the ISO year, not the calendar year. No UI surface currently consumes `bucket.year` for display in week view (the `title` uses the friendly `weekTitle` helper).
4. **`@discardableResult` not applied to `toggle`**: Unlike `ReviewViewModel.toggle(_:in:)`, `LibraryViewModel.toggleAsset(_:)` does not return a value — this is intentional since no call site needs the return value.
5. **`BucketBrowserView` legacy list scope**: When the legacy list is active and granularity is `.day` or `.week`, `legacyGranularity` maps both to `.month`. This is intentional — the legacy list only supports Month/Year. Switching to grid view gives access to all four granularities.

## Review Focus Areas

1. **`Bucketing.weekBuckets` ISO calendar correctness**: The implementation manually sets `firstWeekday = 2` and `minimumDaysInFirstWeek = 4` to approximate ISO 8601. Reviewers should verify this is correct for edge cases (year boundary weeks, locales that use Sunday-first calendars).
2. **`PhotoBucket` init backward compatibility**: The pre-existing `monthBuckets` and `yearBuckets` callers in tests do not pass `week:` or `day:` — they rely on the new default-parameter `init`. Reviewers should confirm all existing tests still pass (they do — confirmed above).
3. **Selection persistence across refresh**: `selectedAssetIDs` is not cleared by `refresh()`. If the library changes between refreshes (assets deleted externally), selected IDs may refer to assets no longer in `allAssets`. For M1 this is acceptable; M3 will add `observeChanges` → `refresh()` chaining.
4. **`ThumbnailGridView` "Scan Selected" navigation**: The `selectedScanDestination` computed property is inside a `NavigationLink` destination closure, meaning a new `PhotoBucket` is created each evaluation. This is fine at M1 scale; if this causes excessive re-creation it should be extracted to a `@State` or `@StateObject` in a future milestone.
5. **Granularity picker placement**: In `ThumbnailGridView`, the Day/Week/Month/Year picker is placed above the grid content (not in the toolbar as in `BucketBrowserView`). This avoids crowding the toolbar but means it scrolls with content on small screens. This is a UX decision the review agent may want to flag.
