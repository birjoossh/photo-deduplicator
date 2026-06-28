# Milestone M6 — Implementation Handoff

**Milestone:** M6
**Task bundle:** TASK-M6-001
**Status:** IMPLEMENTED — ready for review
**Date:** 2026-06-23
**Implementer:** implementer-agent (orchestrated by Claude)

---

## Summary

Fixed the root cause of REQ-128 ("accept the best copy by default") not working.
The bug was in `AnalysisEngine.buildDuplicateGroups`: `keepID` and `preCheckedIDs`
were gated on the best-shot ranking margin (`ConfidenceBucket.from(margin:)`)
instead of on the group's duplicate-similarity confidence. For burst shots and
re-saved copies with near-equal quality, the margin ≈ 0 → `.neutral` →
`keepID = nil`, `preCheckedIDs = []` → user had to pick manually.

After the fix: a confidently-duplicate group always has a deterministic keep
selected and non-keep members pre-checked. The REQ-086 neutral guard is preserved
for genuinely low-similarity-confidence groups.

---

## Files changed

### 1. `App/Models/KeepRecommendation.swift`

Added a new static method `ConfidenceBucket.from(closeness:)` after the existing
`from(margin:)`. This new method maps similarity closeness [0,1] to a confidence
bucket using the `ui_confidence_buckets` thresholds from `config/thresholds-v1.json`:
- closeness ≥ 0.92 (`Thresholds.confidenceBucketHighMin`) → `.high`
- closeness ≥ 0.82 (`Thresholds.confidenceBucketMediumMin`) → `.medium`
- closeness ≥ 0.70 (`Thresholds.confidenceBucketLowMin`) → `.low`
- closeness < 0.70 → `.neutral` (REQ-086 guard)

The existing `from(margin:)` method is unchanged in meaning and now has an
explicit doc comment stating it governs ranking explanation/labeling only.

### 2. `App/Engine/AnalysisEngine.swift`

Three changes:

**a. Added `dHashClusterCloseness` private constant** inside `AnalysisEngine` struct,
before `scan`. Value = `1.0 - Double(Thresholds.hammingThreshold) / 64.0 = 0.875`.
This is the floor closeness for any dHash-formed cluster (any cluster that passed
the Hamming threshold = 8 bits out of 64 has at least this closeness). 0.875 ≥
`confidenceBucketMediumMin` (0.82) → `.medium` → preselection enabled.

**b. Updated `buildDuplicateGroups` signature and body**:
- Added `maxPairCloseness: Double = 0.0` parameter (caller provides the closeness value)
- Added `groupSimilarityConfidence = ConfidenceBucket.from(closeness: maxPairCloseness)` — the NEW gate for preselection
- `keepID` is now gated on `groupSimilarityConfidence == .neutral` (not on `confidenceBucket`)
- For non-neutral groups: added deterministic tiebreak (byteSize desc → creationDate desc → id asc) when `QualityScore.bestShot` returns nil
- `preChecked` switch now uses `groupSimilarityConfidence` instead of `confidenceBucket`; `.low, .medium, .high` all preselect non-keep members
- `groupConfidence` field now stores `maxPairCloseness` (similarity signal) instead of `topScore` (quality proxy)
- `groupType` now uses `maxPairCloseness` directly instead of recomputing from `pairConfidences` inside the function

**c. Updated all three `buildDuplicateGroups` call sites**:
- Mid-ingest progressive emit path (line ~224): passes `maxPairCloseness: dHashClusterCloseness`
- Stage-2 Vision path (line ~283): passes `maxPairCloseness: confidences.map(\.closeness).max() ?? 0.0`
- dHash-only final pass (line ~330): passes `maxPairCloseness: dHashClusterCloseness`

### 3. `Tests/ReclaimTests/ConfidencePreselectionTests.swift`

Four test changes:

**Rewritten** (encoded the bug):
- `testNeutralGroupHasNoPreCheckedIDs`: now asserts burst/flat cluster → keepID != nil + non-keeps pre-checked
- `testNeutralGroupWithNilKeepNeverPreChecksAll`: now asserts 3-member burst/flat → keepID != nil + N-1 pre-checked
- `testLowConfidenceGroupHasNoPreCheckedIDs`: now asserts dHash-formed group has keepID + non-keeps pre-checked (preselection enabled by similarity floor)

**Added**:
- `testLowSimilarityConfidenceGroupIsNeutral`: unit tests `ConfidenceBucket.from(closeness:)` boundaries and verifies the dHash floor invariant (0.875 ≥ .medium, never .neutral)

### 4. `Tests/ReclaimTests/ExplanationTagTests.swift`

Updated `testEngineEmitsNeutralRecommendationWhenScoresAreClose`: changed the
`XCTAssertNil(rec.keepAssetID)` assertion to `XCTAssertNotNil(rec.keepAssetID)`
because after M6 a deterministic keep is chosen even for groups with neutral
ranking confidence. The `XCTAssertEqual(rec.confidenceBucket, .neutral)` assertion
is preserved — the ranking confidence bucket is still `.neutral` for equal-quality
scores (it governs labeling only).

---

## Requirements covered

| Requirement | Coverage |
|-------------|---------|
| REQ-128 | Confidently-duplicate groups default to keeping one copy; non-keeps pre-checked |
| REQ-050 | Preselection is confidence-aware; gated on groupSimilarityConfidence |
| REQ-086 | Groups with similarity closeness < 0.70 (neutral) get nil keepID + empty preCheckedIDs |
| TDS-215 | groupSimilarityConfidence derived from similarity closeness, not ranking margin |
| TDS-216 | preCheckedIDs and keepID gated on groupSimilarityConfidence |
| TDS-009 | Ranking and grouping decisions stay separate in code and tests |
| TDS-038 | groupConfidence now reflects similarity closeness (not ranking quality) |
| TDS-083 | Neutral ranking fallback preserved (confidenceBucket still governs explanation tags) |
| TDS-104 | UI confidence buckets map to explicit threshold ranges (from(closeness:) uses Thresholds.*) |
| TDS-191 | Deterministic tiebreak added: byteSize desc → creationDate desc → id asc |
| TDS-206 | Neutral similarity groups never pre-check any member |

---

## Checks run

```
xcodebuild build -project Reclaim.xcodeproj -scheme Reclaim \
  -destination 'platform=iOS Simulator,id=36AA0743-F494-4909-8627-E6E14DA2D2A5'
→ ** BUILD SUCCEEDED **

xcodebuild test -project Reclaim.xcodeproj -scheme Reclaim \
  -destination 'platform=iOS Simulator,id=36AA0743-F494-4909-8627-E6E14DA2D2A5'
→ ** TEST SUCCEEDED **

ConfidencePreselectionTests: 6 tests, 0 failures
ExplanationTagTests: all passed
GroupTypeClassificationTests: all passed
KeepOverrideTests: all passed
AnalysisEngineTests: all passed
Full suite: all passed
```

---

## Safety constraints preserved

- Junk group semantics unchanged: `junkGroup(...)` still uses all-checked semantics (pre-checks all members). The comment in `buildDuplicateGroups` is preserved.
- Deletion flow: no changes to `ReviewViewModel`, deletion orchestration, or confirmation flow.
- Paywall/entitlements: no changes to `Store`, `EntitlementsGatingTests` still pass.
- Share extension scoping: no changes.
- Threshold config: no changes to `Thresholds.swift` or `thresholds-v1.json`.
- Ranking signal: `ConfidenceBucket.from(margin:)` is unchanged; `confidenceBucket` in `KeepRecommendation` is unchanged in meaning.

---

## Known limitations

None new. The existing KNOWN LIMITATION comment in `scan` (external Task cancellation
during Vision pass returns .empty) is unchanged and pre-dates M6.

---

## Review focus areas

1. `buildDuplicateGroups` body — verify the two-signal separation is correct and that the switch on `groupSimilarityConfidence` covers all cases
2. `dHashClusterCloseness` value (0.875) — verify it is above `confidenceBucketMediumMin` (0.82) and below `exactDuplicateMin` (0.985)
3. All three call sites updated correctly with `maxPairCloseness`
4. Test rewrites correctly encode the new behavior (not the bug)
5. `testEngineEmitsNeutralRecommendationWhenScoresAreClose` in ExplanationTagTests — verify the updated assertion is accurate
6. `groupConfidence` field now holds similarity closeness — verify no downstream code treats it as a quality score in a breaking way
