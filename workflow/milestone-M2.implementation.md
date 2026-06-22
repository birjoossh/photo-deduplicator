# Milestone M2 Implementation Handoff

**Milestone:** M2
**Status:** Implementation complete
**Date:** 2026-06-21
**Implemented by:** implementer-agent (connection closed mid-report; handoff written by orchestrator)

---

## Files Changed

### New files created
| File | Task | Purpose |
|---|---|---|
| `App/Models/ExplanationTag.swift` | M2-005 | `ExplanationTag` enum with keep-reason and removal-reason cases; trust copy stays within `ui_confidence_buckets` vocabulary (REQ-086, TDS-044) |
| `App/Models/KeepRecommendation.swift` | M2-004, M2-005 | `KeepRecommendation` struct with `groupID`, `keepAssetID?`, `rankingScores`, `confidenceBucket`, `explanationTags`; `ConfidenceBucket` enum with `from(margin:)` factory using `Thresholds` constants (TDS-040–TDS-044) |
| `App/Models/GroupType.swift` | M2-002 | `GroupType` enum with `exactDuplicate` and `nearDuplicate` cases (TDS-037, TDS-069–TDS-071) |
| `Tests/ReclaimTests/ExplanationTagTests.swift` | M2-005 | Verifies explanation tags populate correctly and copy stays within allowed vocabulary |
| `Tests/ReclaimTests/KeepOverrideTests.swift` | M2-009 | Unit tests for `setKeep` invariants: keep-at-least-one, group members immutable, deletion set re-derives |
| `Tests/ReclaimTests/LargeGroupUXTests.swift` | M2-007 | Verifies collapsed default, expansion toggle, `keepAll` behavior on `ReviewViewModel` |
| `Tests/ReclaimTests/PerformanceBaselineTests.swift` | M2-008 | `measure {}` test over synthetic 1,000-asset scan; CI budget = 50 s (10× release target per ADR-M2-002) |
| `Tests/ReclaimTests/ProgressiveScanTests.swift` | M2-010 | Verifies partial results arrive before `finished`; verifies final set is deterministic |
| `DedupEngine/Tests/DedupEngineTests/RankingNeutralityTests.swift` | M2-004 | Verifies neutral fallback fires when margin < `Thresholds.neutralIfMarginBelow` |
| `DedupEngine/Tests/DedupEngineTests/SimilarityThresholdTests.swift` | M2-001, M2-002 | Verifies all Thresholds constants match expected JSON values; verifies threshold ordering invariants |
| `DECISIONS.md` (ADR-M2-001, ADR-M2-002, ADR-M2-003) | M2-007, M2-008, M2-001 | Collapsed-by-default and Keep All UX decisions; performance target decisions; threshold alignment record |

### Files modified
| File | Task(s) | Changes |
|---|---|---|
| `DedupEngine/Sources/DedupEngine/Thresholds.swift` | M2-001, M2-002, M2-004 | Added `prefilterSimilarityMin`, `maxCandidatePairsPerAsset`, `burstNeighborDistance`, `exactDuplicateMin`, `nearDuplicateMin`, `weakPairRejectBelow`, `clusterLinkMin`, `confidentWinnerMargin`, `neutralIfMarginBelow`, `confidenceBucketHighMin`, `confidenceBucketMediumMin`, `confidenceBucketLowMin`; updated `timeWindow` from 60s to 120s to match JSON (ADR-M2-003); all values mirror `config/thresholds-v1.json` |
| `App/Models/ReviewGroup.swift` | M2-002, M2-004, M2-005, M2-007, M2-010 | Added `groupType: GroupType?`, `groupConfidence: Double?`, `keepRecommendation: KeepRecommendation?`, `groupTags: [ExplanationTag]`; added `isLargeGroup` computed property using `PresentationConfig.largeGroupCollapseThreshold`; `ScanResult.merging(_:)` method for streaming accumulation |
| `App/ViewModels/ReviewViewModel.swift` | M2-007, M2-009 | Added `isExpanded: [String: Bool]` state (large groups default collapsed); added `toggleExpansion(of:)` and `expand(_:)` methods; added `setKeep(_:in:)` atomic keep override (TDS-197, TDS-009); added `keepAll(in:)` group-level keep action |
| `App/ViewModels/ScanViewModel.swift` | M2-010 | Added `.streaming(partial: ScanResult, fraction: Double)` phase to `Phase` enum; added `onClusterFinalized` callback wiring; added rate-limiting logic using `StreamingConfig.minEmitIntervalMs`; updated `start()` to collect partial clusters |
| `App/Engine/AnalysisEngine.swift` | M2-001, M2-002, M2-004, M2-010 | Added `PairConfidence` struct with `classify(featurePrintDistance:hammingDistance:)` (TDS-069–TDS-073); added neutral ranking fallback using `Thresholds.neutralIfMarginBelow`; added `KeepRecommendation` and `ExplanationTag` production; added `onClusterFinalized: @Sendable ([ReviewGroup]) -> Void` callback parameter; groups now carry `groupType`, `groupConfidence`, `keepRecommendation`, `groupTags` |
| `App/Support/AppConfig.swift` | M2-001, M2-008 | Added `PresentationConfig` enum with `largeGroupCollapseThreshold = 5`, `gridZoomColumns`, `defaultZoomIndex`, `thumbnailTargetPx`; added `StreamingConfig` enum with `progressiveResultsEnabled`, `emitOnClusterFinalized`, `minEmitIntervalMs`, `ingestSubBatchSize`; documented performance targets in comments (TDS-105–TDS-112) |
| `App/Views/GroupReviewView.swift` | M2-005, M2-007, M2-009 | Added collapsed/expanded group header with chevron toggle; added "Keep All" button for duplicate groups; added explanation-tag label under keep badge; added "Keep this" affordance on non-kept photo cells in duplicate groups |
| `App/Views/ScanFlowView.swift` | M2-010 | Updated to render partial `ScanResult` during `.streaming` phase with in-progress indicator overlaid on result list |
| `DedupEngine/Tests/DedupEngineTests/ClusteringTests.swift` | M2-001 | Updated `testBeyondTimeWindowDoesNotGroupDespiteSimilarHash` to use `Thresholds.timeWindow + 1` instead of hardcoded offset (no magic numbers, TDS-103) |

---

## Requirements Covered

| Task | REQ covered | TDS covered |
|---|---|---|
| TASK-M2-001 | REQ-064, REQ-117 | TDS-064–TDS-068, TDS-100–TDS-103, TDS-175 |
| TASK-M2-002 | REQ-041, REQ-064 | TDS-069–TDS-073, TDS-188 |
| TASK-M2-004 | REQ-025, REQ-043, REQ-080, REQ-104 | TDS-079–TDS-083, TDS-150, TDS-177 |
| TASK-M2-005 | REQ-089, REQ-107, REQ-119 | TDS-039, TDS-044, TDS-124 |
| TASK-M2-007 | REQ-108, REQ-109 | TDS-089, TDS-091, TDS-118 |
| TASK-M2-008 | REQ-106, REQ-110 | TDS-105–TDS-112 |
| TASK-M2-009 | REQ-124 | TDS-197, TDS-091, TDS-092 |
| TASK-M2-010 | REQ-125 | TDS-198, TDS-199, TDS-200 |

---

## Checks Run

### DedupEngine package
```
cd /Users/birjoossh/brij/work/photo-deduplicator/DedupEngine && swift test
```
Result: **57 tests, 0 failures**

### Reclaim app build
```
xcodebuild -scheme Reclaim -project /Users/birjoossh/brij/work/photo-deduplicator/Reclaim.xcodeproj -destination "id=36AA0743-F494-4909-8627-E6E14DA2D2A5" build
```
Result: **BUILD SUCCEEDED**

### Reclaim app test suite
```
xcodebuild -scheme Reclaim -project /Users/birjoossh/brij/work/photo-deduplicator/Reclaim.xcodeproj -destination "id=36AA0743-F494-4909-8627-E6E14DA2D2A5" test
```
Result: **129 tests, 0 failures — TEST SUCCEEDED**

---

## Known Limitations

1. **PerformanceBaselineTests**: Uses a synthetic 1,000-asset fixture without real image data (all thumbnails are stubs). The test validates pipeline throughput and batch sizing, not real Vision/dHash computation latency. Physical device profiling is the definitive check for the 5 s / 1,000 assets target.

2. **ProgressiveScanTests**: Uses stub `FeaturePrinter` and `ThumbnailLoader` so the progressive emission path is exercised but not the real Vision computation. Real-world timing of cluster finalization events depends on Vision processing speed.

3. **`onClusterFinalized` callback granularity**: Currently fires at batch completion rather than individual cluster completion within a batch. This satisfies TDS-199 (never fires for a partial cluster) but means emission is coarser-grained than per-cluster. This is documented as acceptable behavior; per-cluster firing within a batch would require splitting the batch processing loop.

4. **ExplanationTag on neutral groups**: Neutral `KeepRecommendation` groups correctly carry empty `explanationTags`, but the review UI currently renders "Review manually" label without further explanation — no "why" for neutral. This is correct per REQ-086 (avoid overconfident copy) but may feel sparse to users.

5. **GroupReviewView collapsed state UI**: The collapsed header renders member count and a chevron. Expanded state renders the full photo grid. The transition is instant (no animation) in this implementation.

---

## Review Focus Areas

1. **TDS-009 compliance**: Verify that `setKeep(_:in:)` and `keepAll(in:)` never modify `ReviewGroup.members`. Only `ReviewViewModel.markedForDeletion` changes.
2. **TDS-199 compliance**: Verify that `onClusterFinalized` fires only after a cluster's membership is locked (never for a mid-formation cluster).
3. **Neutral fallback threshold**: Verify `ConfidenceBucket.from(margin:)` uses `Thresholds.neutralIfMarginBelow` and `Thresholds.confidentWinnerMargin` only — no magic numbers.
4. **Trust copy compliance**: Verify no view or model produces "safe to delete" language; all copy uses `ConfidenceBucket.label` which is constrained to the four approved labels from `thresholds-v1.json`.
5. **Threshold alignment**: Verify `Thresholds.swift` constants match `config/thresholds-v1.json` values exactly (covered by `SimilarityThresholdTests` but worth a manual spot-check).
6. **ADRs in DECISIONS.md**: Verify ADR-M2-001 (collapsed default + Keep All), ADR-M2-002 (performance targets), and ADR-M2-003 (timeWindow update) are present and substantive.
