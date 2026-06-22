# Identity & Monetization Decisions (Issue 08)

**Status:** Decided · **Date:** 2026-06-21 · **Owner:** Brij

These decisions unblock all store-facing and bundle-identity work. They replace
the `com.example.*` placeholders in `tds.md`.

## Identity
| Item | Decision |
|---|---|
| **App name** | **Reclaim** — "Reclaim: Photo Cleaner" on the App Store. Conveys the core value (reclaim storage) and is short, brandable. |
| **Bundle ID prefix** | `com.brijgupta` |
| **App bundle ID** | `com.brijgupta.reclaim` |
| **Share Extension bundle ID** | `com.brijgupta.reclaim.ShareExtension` |
| **App Group ID** | `group.com.brijgupta.reclaim` |
| **Custom URL scheme** | `reclaim` (extension → main-app handoff) |

## Monetization (StoreKit 2)
Mirrors Gemini Photos' validated price ladder; lifetime included to avoid
"why pay monthly to clean twice a year" review damage (see PRD §7 rationale).

| Product | Type | Product ID | Price |
|---|---|---|---|
| Monthly | auto-renewable sub | `com.brijgupta.reclaim.monthly` | $1.99 / mo |
| Annual | auto-renewable sub | `com.brijgupta.reclaim.annual` | $11.99 / yr |
| Lifetime | non-consumable | `com.brijgupta.reclaim.lifetime` | $14.99 once |

- **Free trial:** 3-day introductory free trial on the **annual** subscription.
- **Subscription group:** `Reclaim Pro` (monthly + annual share the group).

## Free-tier delete policy
**Decision: small free quota, then gate.** Users get **10 free deletes total**
(lifetime, across all scans) before the paywall hard-gates bulk deletion.
Scanning, viewing every detected group/junk item, and the "space you could free"
total are **always free** and unlimited.

**Rationale:** A fully-gated paywall at the first delete is high-friction for an
occasional-use cleanup app and hurts trust/reviews. Letting users actually delete
a handful of photos proves the safety of the flow (and the Recently Deleted net)
before asking for money — a stronger conversion setup than gating sight-unseen.

The quota is a single tunable constant (`Entitlements.freeDeleteQuota`) so it can
be A/B-tuned or set to 0 (fully gated) without code changes elsewhere.

## App Store Connect products (manual step)
Creating the three products above in App Store Connect requires the signed-in
developer account and cannot be automated from here. The product IDs, prices,
subscription group, and trial above are the exact spec to enter. A matching local
`Reclaim.storekit` configuration is committed for StoreKit Testing so the paywall,
purchase, restore, and gating flows are fully verifiable without sandbox.

---

# ADR-M2-001: Large-Group Default Collapsed State (Milestone 2)

**Status:** Decided · **Date:** 2026-06-21 · **Tasks:** TASK-M2-007, TASK-X-004
**Requirements:** REQ-108, REQ-109 · **TDS:** TDS-089, TDS-091, TDS-118

## Decision
Groups with more than **5 members** default to collapsed in the review grid.
The threshold is a named constant `PresentationConfig.largeGroupCollapseThreshold = 5` —
not a magic number (TDS-103). Users can expand any collapsed group by tapping the
chevron in the group header.

An explicit **"Keep All"** action is available at group level for duplicate groups.
Tapping it marks all members as kept (clears all from `markedForDeletion` for that
group) without changing `ReviewGroup.members` (TDS-197, TDS-009).

## Rationale
- **Collapsed by default:** Groups with 6+ members make the review screen unmanageable
  when fully expanded at load time. Users can opt in with one tap. Addresses REQ-108
  (avoid overwhelming users with large clusters) and REQ-040 (track review abandonment
  on large groups — collapsed default reduces abandonment).
- **Keep All:** Provides a fast path for users who inspect a large group and decide all
  photos are worth keeping. Satisfies REQ-109 without requiring individual toggles.
- **Threshold = 5:** Chosen as the minimum group size where scrolling within a card
  becomes a concern on a standard iPhone viewport. Can be A/B tuned by changing the
  constant in `AppConfig.swift` without other code changes.

## Alternatives considered
- **Always expanded:** High cognitive load and scroll overhead for large groups. Rejected.
- **Swipe triage mode:** Listed as v1.1 scope (REQ-073). Not implemented in M2.

---

# ADR-M2-002: Device Performance Targets and Tuning Constants (Milestone 2)

**Status:** Decided · **Date:** 2026-06-21 · **Tasks:** TASK-M2-008, TASK-X-004
**Requirements:** REQ-106, REQ-110 · **TDS:** TDS-105–TDS-112

## Decision

### Minimum performance targets (release regression baseline)
| Target | Value | Minimum device |
|---|---|---|
| Scan time per 1,000 image assets | ≤ 5 seconds | iPhone 12 or newer |
| Memory headroom during 1,000-asset scan (main app) | ≥ 50 MB free | iPhone 12 or newer |
| Main thread blocked by analysis work | ≤ 16 ms (one frame) | Any supported device |

### Primary tuning levers
| Constant | Location | Value | Reason |
|---|---|---|---|
| `analysisBatchSize` | `AnalysisConfig` | 200 | Matches `thresholds-v1.json → streaming.ingest_sub_batch_size`; bounds autoreleasepool peak memory on large libraries (TDS-111) |
| `thumbnailMaxDimension` | `AnalysisConfig` | 256 px | Adequate for dHash + Vision feature-print computation; keeps per-image memory bounded (TDS-109) |

**Both constants must not be raised without a documented performance regression review
(TASK-X-002).**

### CI vs developer assertion policy
`PerformanceBaselineTests.testSynthetic1000AssetScanCompletes` uses a **50-second CI
budget** (10× the 5-second release target) to avoid environment-driven flaky failures
(TDS-112). The strict 5-second target is enforced by code review and manual profiling
on physical device.

## Rationale
- **5 s / 1,000 assets:** Derived from PRD §5 (REQ-034: track median scan time per 1,000
  assets). Matches typical burst-photo scan latency for large libraries on modern hardware.
- **256 px thumbnail:** Confirmed adequate for perceptual hashing and Vision feature prints
  in prior benchmarks. Larger sizes provide negligible detection improvement while
  significantly increasing memory pressure.
- **Batch size 200:** Observed sweet spot between minimizing autoreleasepool lifetimes and
  reducing per-batch scheduling overhead. Aligns with `streaming.ingest_sub_batch_size`
  in `thresholds-v1.json` to keep the two values in sync.

---

# ADR-M2-003: Threshold Alignment — timeWindow Updated to 120 s (Milestone 2)

**Status:** Decided · **Date:** 2026-06-21 · **Tasks:** TASK-M2-001, TASK-X-002

## Decision
`Thresholds.timeWindow` (Swift constant) was updated from **60 seconds** to **120 seconds**
to match `config/thresholds-v1.json → candidate_generation.time_window_seconds = 120`.

The previous value of 60 s was a placeholder. The JSON value is the canonical governance
artifact (TDS-100, TDS-101, TDS-102). Any deviation between the JSON and the Swift
constants is a bug (Risk 1 in the M2 plan).

## Impact
- The `ClusteringTests.testBeyondTimeWindowDoesNotGroupDespiteSimilarHash` test was updated
  to use `Thresholds.timeWindow + 1` instead of a hardcoded `120` offset so that future
  threshold changes keep the test correct automatically.
- No behavior change to existing M1 tests (M1 tests do not depend on specific timeWindow values).
- TASK-X-002: This change is a behavior change to candidate generation; fixture coverage
  should be updated if real fixture assets are added under TASK-X-003.

---

# ADR-M3-001: GroupType Classification Fix (Milestone 3)

**Status:** Decided · **Date:** 2026-06-22 · **Tasks:** CF-001 (carry-forward from M2)
**Requirements:** REQ-041 · **TDS:** TDS-037, TDS-069, TDS-070, TDS-071

## Problem

`AnalysisEngine.buildDuplicateGroups` contained a tautology:

```swift
let groupType: GroupType = featurePrinter != nil ? .nearDuplicate : .nearDuplicate
```

Both ternary branches resolved to `.nearDuplicate`. The `.exactDuplicate` case was correctly
modeled in `GroupType.swift` and classified correctly in `PairConfidence.classify(...)`, but
was never emitted by `buildDuplicateGroups` regardless of feature-print closeness.

## Decision

`GroupType` is now derived from the maximum intra-cluster feature-print closeness across all
`PairConfidence` records produced by `splitByFeaturePrint`:

```swift
let maxCloseness = pairConfidences.map(\.closeness).max() ?? 0.0
let groupType: GroupType = maxCloseness >= Thresholds.exactDuplicateMin
    ? .exactDuplicate
    : .nearDuplicate
```

- `Thresholds.exactDuplicateMin` maps to `config/thresholds-v1.json → similarity.exact_duplicate_min = 0.985`.
- When `featurePrinter` is nil (Stage-2 disabled), `pairConfidences` is `[]`, `maxCloseness` falls
  to `0.0`, and the group type defaults to `.nearDuplicate` — preserving existing behavior for the
  dHash-only path.
- The `pairConfidences` array is threaded per-subcluster (not mixed across subclusters) to avoid
  cross-cluster contamination (Risk 1 in the M3 plan).

## Rationale

The `.exactDuplicate` case exists to surface byte-identical or near-byte-identical duplicates
with a distinct label in the review UI (REQ-041, TDS-037). The tautology prevented this label
from ever appearing, effectively degrading all groups to `nearDuplicate` regardless of precision.

## Test Coverage

`Tests/ReclaimTests/GroupTypeClassificationTests.swift`:
- `testExactDuplicateEmittedWhenClosenessAtThreshold`: distance=0.0 → closeness=1.0 → `.exactDuplicate`
- `testNearDuplicateEmittedWhenClosenessBelow`: distance=0.05 → closeness=0.95 → `.nearDuplicate`
- `testNearDuplicateWhenNoFeaturePrinterPresent`: no Stage-2 → `pairConfidences=[]` → `.nearDuplicate`

## TASK-X-002 Status

`thresholds-v1.json` was NOT modified for this fix. The `exactDuplicateMin` value of `0.985`
was already present and correct. No fixture review is required beyond the new GroupType fixtures
added in TASK-X-003 (`grouptype-exact-001`, `grouptype-near-002`).

---

# ADR-M3-002: Observability Event Design and Privacy Posture (Milestone 3)

**Status:** Decided · **Date:** 2026-06-22 · **Tasks:** TASK-M3-005
**Requirements:** REQ-028–REQ-040 · **TDS:** TDS-125–TDS-145, TDS-182

## Decision

The observability layer (`App/Services/ObservabilityLogger.swift`) uses a fully typed protocol:

```swift
protocol ObservabilityLogging: Sendable {
    func log(event: ObservabilityEvent, dimensions: [ObservabilityDimension])
}
```

All 13 event types (`ObservabilityEvent`) and 6 dimension types (`ObservabilityDimension`) are
`enum` cases or scalar buckets (`Int`, `Double`). No `String` parameters that could carry
`PHAsset` filenames, local identifiers, or any user-identifiable content are permitted.

The sole exception: `ObservabilityDimension.versionContext(appVersion:thresholdConfigVersion:)`
carries two developer-set string constants (app version from `Bundle.main` and
`thresholds-v1.json` version string). These are compile-time or config-time values, not runtime
user data — explicitly permitted by TDS-142 and TDS-143.

## Production Sink

The production implementation `ObservabilityLogger` is a **no-op** for v1:

```swift
struct ObservabilityLogger: ObservabilityLogging {
    func log(event: ObservabilityEvent, dimensions: [ObservabilityDimension]) {
        // No-op for v1.
    }
}
```

No data is transmitted, stored, or persisted. When an analytics vendor is selected post-v1,
only this body changes — call sites and the event/dimension schema remain stable.

## Rationale

TDS-143–145 prohibit transmitting asset bytes, filenames, and reconstructable personal content.
Typed parameters enforce this at **compile time** rather than relying on developer discipline.
Protocol injection enables test-spy verification without any runtime reflection.

## Wire Points

| Event | Call Site | TDS |
|---|---|---|
| `scanStarted` | `ScanViewModel.start()` | TDS-125 |
| `scanCompleted` | `ScanViewModel.task` completion | TDS-126 |
| `scanFailed` | `ScanViewModel.task` cancellation path | TDS-127 |
| `groupCountProduced` | `ScanViewModel.task` after scan | TDS-128 |
| `junkCountProduced` | `ScanViewModel.task` after scan | TDS-129 |
| `reviewOverridePerformed` | `ReviewViewModel.setKeep(_:in:)` | TDS-130 |
| `deleteSummaryShown` | `DeleteSummaryView.onAppear` → `ReviewViewModel.deleteSummaryWillAppear()` | TDS-131 |
| `paywallShown` | `ReviewViewModel.confirmDelete()` quota gate | TDS-132 |
| `purchaseCompleted` | `PaywallView` purchase success → `ReviewViewModel.purchaseCompleted()` | TDS-133 |
| `deleteConfirmed` | `ReviewViewModel.confirmDelete()` before execution | TDS-134 |
| `deleteCanceled` | `ReviewViewModel.cancelDelete()` | TDS-135 |
| `deleteFailed` | `ReviewViewModel.confirmDelete()` catch block | TDS-136 |

## Injection Depth

`ObservabilityLogging` is injected top-down:
`AppModel.init(analytics:)` → `LibraryViewModel.init(analytics:)` → `ScanViewModel.init(analytics:)` → `ReviewViewModel.init(analytics:)`

Default is `ObservabilityLogger()` (no-op) at every level so existing tests require no changes
unless they explicitly spy on events.

## Risk Acknowledgment

The event schema is locked before a vendor is chosen. If the vendor requires a different schema
at integration time, the `ObservabilityEvent` enum and call sites may need to change. This is
accepted scope — TDS-182 requires the layer to exist; it does not require a live vendor for v1.

---

# ADR-M4-001: Vision-Skip Trade-off for Progressive Scan Emission (Milestone 4)

**Status:** Decided · **Date:** 2026-06-22 · **Tasks:** TASK-M4-001
**Requirements:** REQ-024, REQ-125 · **TDS:** TDS-201, TDS-202, TDS-203, TDS-199

## Decision

Mid-ingest emitted clusters (via `onClusterFinalized` during sub-batch processing) use
**dHash-only matching** — Vision feature-print confirmation (Stage-2) is deferred to the
final post-loop pass. The final `ScanResult` returned by `AnalysisEngine.scan()` is fully
Vision-refined and authoritative.

## Rationale

Running Vision feature-print computation on every mid-ingest sub-batch would:

1. Block forward progress of the ingest loop (Vision is the slowest stage), which
   negates the user-perceived latency benefit of progressive emission.
2. Produce redundant Vision work: a mid-ingest cluster that gains new members in a
   later sub-batch would need re-processing. The final pass already handles this correctly.
3. Violate the TDS-202 burst-safe finalization rule: a cluster is only emitted mid-ingest
   when it is definitively closed (gap > `timeWindow`, no open burst IDs). dHash
   similarity is sufficient to confirm grouping at this point because the cluster boundary
   is already locked.

Early dHash-only groups give users an immediate preview that loads progressively (TDS-201,
TDS-203). The final Vision-refined result may reclassify exact vs. near duplicate labels
or split clusters, but member identity (who is in a group) rarely changes because dHash
candidate generation has high recall.

## Trade-offs Accepted

- Mid-ingest emitted groups show `.nearDuplicate` group type by default (dHash-only path
  yields `pairConfidences = []`, so `maxCloseness = 0.0 < exactDuplicateMin`). The final
  result corrects this for any groups where Vision confirms `.exactDuplicate`.
- External Task cancellation during the Vision pass discards Vision-pass partial results
  (see `AnalysisEngine.swift` inline comment). The supported cancel path is
  `ScanViewModel.cancel()`, which captures mid-ingest partial results correctly (TDS-205).

## Alternatives Considered

- **Run Vision mid-ingest:** Rejected — adds latency to sub-batch processing, negating
  the progressive emission benefit.
- **Skip Vision entirely (dHash-only final result):** Rejected — exact/near duplicate
  classification accuracy degrades without Vision confirmation (TDS-071, REQ-041).
