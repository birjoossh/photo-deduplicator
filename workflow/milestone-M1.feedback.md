# Milestone M1 Review Feedback

## Metadata
- Milestone ID: M1
- Iteration: 0
- Reviewer: review-agent
- Reviewed artifacts:
  - `workflow/milestone-M1.plan.md`
  - `workflow/milestone-M1.implementation.md`
  - `TASKS.md`
  - `prd.md`, `tds.md`
  - `App/Views/ThumbnailGridView.swift`
  - `App/Models/PhotoBucket.swift`
  - `App/ViewModels/LibraryViewModel.swift`
  - `App/Support/AppConfig.swift`
  - `App/Views/BucketBrowserView.swift`
  - `App/Views/PermissionView.swift`
  - `App/Views/RootView.swift`
  - `App/Services/PhotoLibraryService.swift`
  - `App/Services/PhotoKitLibraryService.swift`
  - `Tests/ReclaimTests/ScopeIsolationTests.swift`
  - `Tests/ReclaimTests/AuthorizationStateTests.swift`
  - `Tests/ReclaimTests/ThumbnailGridTests.swift`
  - `Tests/ReclaimTests/BucketingTests.swift`
  - `Tests/ReclaimTests/ReviewSelectionTests.swift`
  - `Tests/ReclaimTests/Support/TestSupport.swift`
  - `config/thresholds-v1.json`
- Outcome: approved_with_minor_notes

## Summary

All nine M1 tasks are marked complete in `TASKS.md` and the implementation evidence supports this. The four tasks with new code (TASK-M1-003, M1-006, M1-008, M1-009) are fully implemented with corresponding test files; the five pre-existing tasks are corroborated by direct code inspection during this review. The authorization state machine is centralized in `LibraryViewModel` and backed by the `PhotoLibraryServicing` protocol, with `RootView` routing exclusively through that single source of truth. Scope isolation is correctly implemented: `LibraryViewModel.assets(in:)` filters by the bucket's `assetIDs` set and `ScopeIsolationTests` verifies multi-bucket non-leakage and year-granularity isolation. The new `ThumbnailGridView` delivers the four-granularity grid with selection model, pinch-to-zoom sourced from `PresentationConfig`, and the zoom-never-mutates-selection invariant (TDS-196) enforced structurally. Privacy guarantees hold: `isNetworkAccessAllowed = false` is set in `PhotoKitLibraryService`, no network imports exist anywhere in the modules inspected, and the on-device assertion is stated in the UI copy. Three low-severity notes are raised below; none are blocking.

## Findings

### Finding 1
- Severity: low
- Type: correctness
- Files: `App/Views/ThumbnailGridView.swift:197-199`
- Requirement refs: `REQ-122`, `TDS-195`
- Problem: `BucketSectionHeader.allSelected` evaluates `Set(bucket.assetIDs).isSubset(of: libraryVM.selectedAssetIDs)`. An empty set is always a subset of any set, so a bucket with zero `assetIDs` would render a filled checkmark icon even though no assets are selected.
- Why it matters: All four bucketing functions exclude empty buckets in production, so this cannot occur via normal `refresh()` paths. However the synthetic "Scan Selected" bucket in `selectedScanDestination` is passed through `ScanFlowView`, not through `BucketSectionHeader`, so the risk is currently theoretical. A future code path that constructs a `PhotoBucket` with an empty `assetIDs` array and passes it to a header could mislead the user into believing all assets are selected.
- Required fix: Guard the predicate: `!bucket.assetIDs.isEmpty && Set(bucket.assetIDs).isSubset(of: libraryVM.selectedAssetIDs)`. The fix is a one-line change.
- Verification needed: Add a `testAllSelectedReturnsFalseForEmptyBucket` unit test in `ThumbnailGridTests`.

### Finding 2
- Severity: low
- Type: correctness
- Files: `App/Views/ThumbnailGridView.swift:76-77`
- Requirement refs: `REQ-123`, `TDS-196`
- Problem: `cellSize` derives the grid cell width from `UIScreen.main.bounds.width`. `UIScreen.main` is deprecated in iOS 16+ and returns incorrect values in multitasking window contexts (Split View, Slide Over). iPhone does not support these modes in iOS 18, so this is not a functional defect for the current M1 iPhone-only target.
- Why it matters: The code produces a deprecation warning at compile time and will break if the app is ever targeted at iPad or if Apple changes the iPhone window model. The correct alternative is `GeometryReader` or `containerRelativeFrame` from the SwiftUI environment.
- Required fix: Not required for M1 approval. Recommended as future work for M2 or M3.
- Verification needed: None required for M1.

### Finding 3
- Severity: low
- Type: correctness
- Files: `App/Views/ThumbnailGridView.swift:126-167`
- Requirement refs: `REQ-122`, `TDS-195`
- Problem: The `selectedScanDestination` computed property used as the `NavigationLink` destination creates a new `UUID()` on every evaluation (`id: "selection-\(UUID().uuidString)"`), so the synthetic `PhotoBucket`'s `id` field changes on every view-body redraw. This is not a correctness defect at M1 because no navigation or persistence logic keys on the synthetic bucket's `id` field.
- Why it matters: Repeated `UUID()` calls create an identity-unstable destination object that could cause unexpected re-renders or navigation stack issues in future milestones if the bucket `id` is consumed downstream.
- Required fix: Not required for M1 approval. For M2/M3: extract the scan destination into a `@State` property populated once on a tap action rather than inside a `NavigationLink` destination closure.
- Verification needed: None required for M1.

## Positives

- Authorization state is owned by exactly one object (`LibraryViewModel`) and the protocol abstraction (`PhotoLibraryServicing`) ensures the state machine is fully testable without PhotoKit. `RootView` routes by `libraryVM.authStatus` with no duplication. This satisfies TDS-054 through TDS-058 and the plan's risk mitigation for authorization fragmentation.
- `LibraryViewModel.refresh()` guards on `authStatus == .authorized || authStatus == .limited` before fetching. `AuthorizationStateTests` covers all five auth states (notDetermined, authorized, limited, denied, restricted) plus `requestAccess()` transitions with 14 focused test cases. The denied/restricted states are cleanly distinguished from limited-but-usable.
- Scope isolation is mechanically correct and cannot silently regress: `assets(in:)` intersects `allAssets` with the bucket's `assetIDs` set, meaning a caller can only retrieve assets the bucket already knows about. `ScopeIsolationTests` verifies out-of-bucket exclusion, multi-bucket non-leakage, year-granularity isolation, identifier-based fetch filtering, empty-ID list, and non-existent IDs — covering TDS-055, TDS-064, TDS-068, and REQ-048.
- `Bucketing.weekBuckets` correctly constructs an ISO 8601 calendar by setting `firstWeekday = 2` (Monday) and `minimumDaysInFirstWeek = 4`, rather than relying on the device locale. This is the correct approximation for ISO 8601 on Apple platforms.
- `PhotoKitLibraryService` sets `isNetworkAccessAllowed = false` on all `PHImageRequestOptions`, enforcing the on-device privacy invariant (TDS-003, TDS-004, TDS-143). No `URLSession`, `URLRequest`, or network import was found in any module inspected during this review.
- `PresentationConfig.gridZoomColumns` values are validated against `config/thresholds-v1.json` in `testGridZoomColumnsMatchJSONValues`, keeping the inlined constants and the JSON in sync per TASK-X-002 intent. The zoom-never-mutates-selection invariant (TDS-196) is structurally enforced: the `MagnificationGesture` handler touches only `@State zoomIndex` and `magnifyScale`; `selectedAssetIDs` is never referenced.
- `PhotoBucket` init backward compatibility is preserved via default parameters for `week` and `day`. All pre-existing callers in `BucketingTests`, `ReviewSelectionTests`, and production code compile and pass without modification.
- `PermissionView` handles `.denied` and `.limited` states with a Settings deeplink (TDS-124, REQ-060, REQ-061), and `LimitedAccessBanner` provides an inline recovery path in the legacy list view. `PermissionView` also displays the on-device privacy assurance copy required by REQ-070.
- All 9 M1 tasks are checked `[x]` in `TASKS.md`. The implementation artifact reports all test suites passing.
- `PhotoKitLibraryService.map(_:)` includes `@unknown default: return .denied`, safely handling any future `PHAuthorizationStatus` cases Apple may introduce.

## Residual risks

- `ThumbnailGridView` does not render the `LimitedAccessBanner` that `BucketBrowserView.legacyBucketList` renders. When the grid is the default home screen, users with `.limited` access see the grid without an in-grid advisory. The recovery path is still available via `PermissionView` on first launch and via the legacy list toggle, but it is not prominent in the default experience. This is a UX gap, not a safety or privacy issue, and is acceptable at M1. Recommended for M2 UX refinement.
- `selectedAssetIDs` is not cleared on `refresh()`. If assets are deleted externally between refreshes, stale IDs remain in the selection set. No safety risk exists at M1 because stale IDs produce an empty `assets(in:)` result for the synthetic bucket. M3 will add `observeChanges` -> `refresh()` chaining per the implementation notes.
- ISO week year boundary: `weekBuckets` sorts and titles buckets using `yearForWeekOfYear` (the ISO year). For the last ISO week of a calendar year (weeks that span December into January), the displayed year in the title will be the ISO year, not the calendar year. This is correct ISO 8601 behavior. No UI surface currently consumes `bucket.year` for the week granularity display.
- No UI snapshot or UI automation tests exist for `ThumbnailGridView`. Grid logic is unit-tested at the `LibraryViewModel` and `Bucketing` layer. This is consistent with the existing codebase posture and is flagged in the implementation artifact. Acceptable for M1; should be addressed before v1 App Store release.

## Decision

- Outcome: approved_with_minor_notes
- Next action: milestone_done

All three findings are low-severity. No high-severity or medium-severity issues were found. The three high-scrutiny areas from REVIEW.md (Photos authorization and limited-access handling, privacy / on-device-only guarantees, scope isolation) are all correctly implemented and tested. Finding 1 (empty-bucket `allSelected` edge case) is a one-line fix recommended before M2 adds new bucket construction paths, but it is not blocking. Findings 2 and 3 are safely deferrable. The orchestrator may advance to M2.
