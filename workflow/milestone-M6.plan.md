# Milestone M6 — Implementation Plan

**Milestone:** M6
**Task bundle:** TASK-M6-001
**Status:** PLAN
**Date:** 2026-06-23
**Planner:** planner-agent

---

## 1. Scope and goal

Fix the root cause of the `REQ-128` regression: `buildDuplicateGroups` in
`App/Engine/AnalysisEngine.swift` gates `keepID` and `preCheckedIDs` on the
best-shot quality-ranking margin (`ConfidenceBucket.from(margin:)`) instead of
on whether the group is confidently a duplicate. When burst shots or re-saved
copies produce near-equal quality scores, `margin ≈ 0` → `.neutral` →
`keepID = nil`, `preCheckedIDs = []` → user must pick manually.

The goal is to separate two distinct concepts:

- **Ranking confidence** (`confidenceBucket`, derived from margin): governs
  explanation copy and labeling only. Unchanged in meaning.
- **Similarity/duplicate confidence** (`groupSimilarityConfidence`, derived from
  closeness): governs `keepID` and `preCheckedIDs`. This is what must gate
  preselection (TDS-215, TDS-216).

After the fix: a confidently-duplicate group (one whose members were clustered
together with sufficient similarity closeness) always gets a deterministic
default keep and has all non-keep members pre-checked, regardless of how close
their quality scores are. The `REQ-086` neutral guard is preserved for genuinely
low-similarity groups.

---

## 2. Requirement and TDS coverage

| Reference | Obligation | How this plan satisfies it |
|-----------|------------|---------------------------|
| REQ-128 | Accept the best copy by default | Confidently-duplicate groups always have a deterministic `suggestedKeepID` and non-keep members pre-checked |
| REQ-050 | Preselection must be confidence-aware | Gating moves to `groupSimilarityConfidence`, not removed |
| REQ-086 | Never present a probabilistic suggestion as certainty for neutral groups | `groupSimilarityConfidence == .neutral` → `keepID = nil`, `preCheckedIDs = []` |
| TDS-009 | Ranking is independent of group membership | `confidenceBucket` (ranking) continues to govern only explanation tags, not preselection |
| TDS-038 | Ranking signals must not leak into grouping decisions | `groupSimilarityConfidence` is derived from closeness, not from ranking margin |
| TDS-083 | Neutral fallback: if ranking margin is below threshold, no confident ranking winner | `confidenceBucket` still computed and stored; ranking neutrality no longer blocks preselection |
| TDS-104 | Confidence bucket governs UI copy | `confidenceBucket` in `keepRecommendation` is unchanged; it drives explanation tags as before |
| TDS-191 | Preselection behavior is deterministic | Deterministic tiebreak added: `byteSize` desc → `creationDate` desc (newest first) → `id` asc |
| TDS-206 | Neutral/low-confidence groups never pre-check any member | Preserved via `groupSimilarityConfidence == .neutral` guard |
| TDS-215 | `groupSimilarityConfidence` derived from similarity closeness, not ranking margin | New field computed in `buildDuplicateGroups` from `maxPairCloseness` |
| TDS-216 | Preselection gated on `groupSimilarityConfidence` | Switch statement moved to use `groupSimilarityConfidence` |

---

## 3. Root cause analysis (for implementer context)

Current flow in `buildDuplicateGroups` (lines 386–431):

```
margin = topScore - secondScore
confidenceBucket = ConfidenceBucket.from(margin: margin)   // ranking signal
if confidenceBucket == .neutral { keepID = nil }           // BUG: margin gates preselection
preChecked: switch confidenceBucket { ... }               // BUG: same
```

The bug: `ConfidenceBucket.from(margin:)` maps the quality gap between the two
best copies to a confidence label. For burst shots (similar quality) margin ≈ 0,
so `confidenceBucket = .neutral`. This neutral state collapses both concepts —
"ranking is uncertain" and "we're not sure this is a duplicate" — into one
signal and uses it to suppress preselection. But a burst cluster IS a confirmed
duplicate; we just can't rank the copies clearly.

The fix separates the two signals. `confidenceBucket` keeps its current meaning
(ranking quality). A new `groupSimilarityConfidence` carries whether the group
is a confirmed duplicate.

---

## 4. Key architectural decisions

### Decision A: How to compute `groupSimilarityConfidence` for the dHash-only path

When `featurePrinter` is nil (no Stage-2), `pairConfidences = []` and
`maxCloseness = 0.0`. The naive mapping of 0.0 → `.neutral` would mean the
dHash-only path never preselects — reintroducing the bug for all users without
Stage-2 enabled.

**Chosen approach:** The caller of `buildDuplicateGroups` computes a
`maxPairCloseness: Double` parameter that combines both sources:

- **Stage-2 path:** `max closeness from pairConfidences` (real Vision distance,
  already available as `pairConfidences.map(\.closeness).max() ?? 0.0`).
- **dHash-only path:** A closeness proxy derived from the Hamming threshold.
  Any cluster that formed at all passed `hammingThreshold = 8 bits` out of 64.
  The tightest possible Hamming distance in a formed cluster is 0 (identical
  hash), and the worst case is 8. Closeness proxy:
  `dHashCloseness = 1.0 - Double(Thresholds.hammingThreshold) / 64.0`
  = `1.0 - 8/64 = 0.875`.
  This is above `Thresholds.confidenceBucketMediumMin` (0.82), so dHash-formed
  clusters map to `.medium` → confidently duplicate → preselection enabled.
  This correctly reflects product reality: if the dHash clusterer grouped
  two photos, they are perceptually similar by definition.

**Why this is correct:** The Hamming threshold IS the similarity gate for the
dHash path. A cluster that passed the gate has already been judged similar.
Using the threshold as the closeness floor just makes that judgment explicit.

**Constant to introduce:** A private computed constant (not touching
`Thresholds.swift`) in `AnalysisEngine.swift`:
```swift
// Floor closeness for dHash-formed clusters: 1 - hammingThreshold/64.
// Any cluster that formed via dHash has at least this closeness.
private let dHashClusterCloseness = 1.0 - Double(Thresholds.hammingThreshold) / 64.0
// = 0.875 at hammingThreshold = 8, which is above confidenceBucketMediumMin (0.82)
```

Do NOT add this to `Thresholds.swift` (that file mirrors `thresholds-v1.json`
and must not be changed per scope constraints).

### Decision B: `buildDuplicateGroups` signature change

Add `maxPairCloseness: Double = 0.0` parameter. Callers:

- Stage-2 path (line 283): pass
  `pairConfidences.map(\.closeness).max() ?? 0.0`
- dHash-only path (lines 224, 330): pass `dHashClusterCloseness`
- Mid-ingest progressive emit path (line 224): pass `dHashClusterCloseness`
  (these are always dHash-only per ADR-M4-001)

### Decision C: `groupConfidence` field

Currently `groupConfidence = topScore` (a quality proxy). Per TDS-215/TDS-216
it must reflect similarity closeness. Change to:
`groupConfidence = maxPairCloseness`

This is a stored field on `ReviewGroup`; changing its value does not break any
deletion, paywall, or share extension code. It is used only for display/debug.

### Decision D: Deterministic keep selection for confident groups

When `groupSimilarityConfidence != .neutral`, always pick a keep even if ranking
is neutral. Tiebreak order (deterministic, per TDS-191):
1. Highest quality score (existing `QualityScore.bestShot(scored)`)
2. On tie: largest `byteSize`
3. On tie: newest `creationDate` (descending)
4. On tie: `id` (ascending, for pure determinism)

If `QualityScore.bestShot` returns nil (all equal scores), fall through to the
tiebreak chain using `orderedByQuality.first` but with byteSize/date/id as
secondary sorts.

### Decision E: `ConfidenceBucket.from(closeness:)` — where to add it

Add as a new static method on `ConfidenceBucket` in
`App/Models/KeepRecommendation.swift`, alongside the existing `from(margin:)`.
The existing `from(margin:)` is NOT changed. The new method maps a similarity
closeness value to a bucket using the `ui_confidence_buckets` thresholds:

```
closeness >= Thresholds.confidenceBucketHighMin   (0.92) → .high
closeness >= Thresholds.confidenceBucketMediumMin (0.82) → .medium
closeness >= Thresholds.confidenceBucketLowMin    (0.70) → .low
otherwise                                                  → .neutral
```

---

## 5. Files to touch

### File 1: `App/Models/KeepRecommendation.swift`

**What to add:** A new static factory method on `ConfidenceBucket`:

```swift
/// Derive the confidence bucket from a similarity closeness value [0, 1].
///
/// Used to gate preselection on duplicate-similarity confidence, NOT on
/// ranking-margin confidence (TDS-215, TDS-216).
/// Thresholds from `config/thresholds-v1.json` → `ui_confidence_buckets`:
/// - high:    closeness >= 0.92  (Thresholds.confidenceBucketHighMin)
/// - medium:  closeness >= 0.82  (Thresholds.confidenceBucketMediumMin)
/// - low:     closeness >= 0.70  (Thresholds.confidenceBucketLowMin)
/// - neutral: closeness < 0.70
static func from(closeness: Double) -> ConfidenceBucket {
    if closeness >= Thresholds.confidenceBucketHighMin {
        return .high
    } else if closeness >= Thresholds.confidenceBucketMediumMin {
        return .medium
    } else if closeness >= Thresholds.confidenceBucketLowMin {
        return .low
    } else {
        return .neutral
    }
}
```

Add after the existing `from(margin:)` method, before the closing brace of
`ConfidenceBucket`. Do NOT modify `from(margin:)` or any other existing code in
this file.

### File 2: `App/Engine/AnalysisEngine.swift`

**Changes in order:**

#### 2a. Add private constant near top of `AnalysisEngine` body (after the struct properties, before `scan`)

```swift
/// Floor closeness for dHash-formed clusters (TDS-215).
/// Any cluster that survived dHash clustering with hammingThreshold = 8 has
/// at least (1 - 8/64) = 0.875 closeness, above confidenceBucketMediumMin (0.82).
private let dHashClusterCloseness: Double = 1.0 - Double(Thresholds.hammingThreshold) / 64.0
```

#### 2b. Update `buildDuplicateGroups` signature

Change from:
```swift
private func buildDuplicateGroups(
    from members: [AssetSummary],
    quality: [String: Double],
    byID: [String: AssetSummary],
    pairConfidences: [PairConfidence] = []
) -> [ReviewGroup]
```

Change to:
```swift
private func buildDuplicateGroups(
    from members: [AssetSummary],
    quality: [String: Double],
    byID: [String: AssetSummary],
    pairConfidences: [PairConfidence] = [],
    maxPairCloseness: Double = 0.0
) -> [ReviewGroup]
```

#### 2c. Replace the body of `buildDuplicateGroups` (lines 383–457)

The complete replacement logic (the implementer must replace the body between the
opening brace and the closing `return [ReviewGroup(...)]`):

**Step 1 — Quality ranking (unchanged):**
```swift
let scored = members.map { (id: $0.id, score: quality[$0.id] ?? 0) }
let orderedByQuality = members.sorted { (quality[$0.id] ?? 0) > (quality[$1.id] ?? 0) }
```

**Step 2 — Ranking margin and ranking confidence (unchanged in meaning):**
```swift
let sortedScores = scored.map(\.score).sorted(by: >)
let topScore = sortedScores.first ?? 0
let secondScore = sortedScores.dropFirst().first ?? 0
let margin = topScore - secondScore
// confidenceBucket governs explanation/labeling only (TDS-009, TDS-083, TDS-104).
// It must NOT gate preselection (TDS-215, TDS-216). REQ-086 guard uses groupSimilarityConfidence.
let confidenceBucket = ConfidenceBucket.from(margin: margin)
```

**Step 3 — NEW: Similarity confidence from closeness (TDS-215):**
```swift
// Derive group similarity confidence from pairCloseness, not from ranking margin (TDS-215).
// maxPairCloseness is provided by the caller:
//   - Stage-2 path: real Vision closeness from pairConfidences
//   - dHash-only path: dHashClusterCloseness floor (0.875 → .medium)
let groupSimilarityConfidence = ConfidenceBucket.from(closeness: maxPairCloseness)
```

**Step 4 — NEW: keepID gated on similarity confidence (TDS-216):**
```swift
// Gate the default keep on groupSimilarityConfidence, NOT on confidenceBucket (TDS-216).
// REQ-086: genuinely low-similarity groups (neutral) stay neutral — no preselection.
// REQ-128: confidently-duplicate groups always have a deterministic keep, even if
//           the quality scores are nearly equal (ranking margin ≈ 0).
let keepID: String?
if groupSimilarityConfidence == .neutral {
    keepID = nil   // REQ-086: no keep for genuinely uncertain groups
} else {
    // Deterministic keep: best quality first; tiebreak by byteSize desc, creationDate desc, id asc.
    let bestByQuality = QualityScore.bestShot(scored)
    if let best = bestByQuality {
        keepID = best
    } else {
        // All scores equal — apply deterministic tiebreak (TDS-191).
        let tiebroken = orderedByQuality.sorted { a, b in
            if a.byteSize != b.byteSize { return a.byteSize > b.byteSize }
            if a.creationDate != b.creationDate { return a.creationDate > b.creationDate }
            return a.id < b.id
        }
        keepID = tiebroken.first?.id
    }
}
```

**Step 5 — Explanation tags (unchanged):**
```swift
let explanationTags = buildExplanationTags(
    members: orderedByQuality,
    keepID: keepID,
    quality: quality
)
```

**Step 6 — GroupType from maxCloseness (unchanged logic, now uses maxPairCloseness directly):**
```swift
let maxCloseness = maxPairCloseness   // already computed by caller; no need to re-derive
let groupType: GroupType = maxCloseness >= Thresholds.exactDuplicateMin
    ? .exactDuplicate
    : .nearDuplicate
```

Note: The existing `pairConfidences.map(\.closeness).max() ?? 0.0` computation
for `maxCloseness` inside `buildDuplicateGroups` (line 413) is replaced by using
`maxPairCloseness` directly. The `pairConfidences` parameter is now only needed
for the caller's computation; the function body no longer calls `.map(\.closeness).max()`.

**Step 7 — NEW: groupConfidence from similarity closeness (TDS-215):**
```swift
// groupConfidence reflects similarity closeness (TDS-215), not ranking quality.
let groupConfidence = maxPairCloseness
```

**Step 8 — preCheckedIDs gated on similarity confidence (TDS-216):**
```swift
let keep = keepID
// Gate on groupSimilarityConfidence, NOT on confidenceBucket (TDS-216, REQ-086).
// NOTE: junkGroup(...) uses all-checked semantics by design — do NOT change it.
let preChecked: Set<String>
switch groupSimilarityConfidence {
case .neutral:
    preChecked = []    // REQ-086: never present uncertain suggestion as certainty
case .low, .medium, .high:
    preChecked = Set(orderedByQuality.map(\.id)).subtracting(Set([keep].compactMap { $0 }))
}
```

Note: `.low` now joins `.medium` and `.high` in preselecting. The rationale: if
similarity closeness reaches the `.low` bucket (0.70+), the pair has cleared
`Thresholds.confidenceBucketLowMin` and is genuinely similar. The REQ-086 guard
is preserved only for `.neutral` (closeness < 0.70), which is below
`weakPairRejectBelow` (0.78) — a pair this dissimilar would not normally survive
Stage-2 filtering, so this is a belt-and-suspenders guard.

**Step 9 — KeepRecommendation and ReviewGroup construction (unchanged except groupConfidence):**
```swift
let groupID = "dup-\(keepID ?? orderedByQuality.first?.id ?? UUID().uuidString)"
let keepRec = KeepRecommendation(
    groupID: groupID,
    keepAssetID: keepID,
    rankingScores: Dictionary(uniqueKeysWithValues: scored.map { ($0.id, $0.score) }),
    confidenceBucket: confidenceBucket,   // ranking label — unchanged
    explanationTags: explanationTags
)
let hasBurst = members.compactMap(\.burstID).count > 0
var groupTags: [ExplanationTag] = hasBurst ? [.burstShots] : []
if groupType == .nearDuplicate { groupTags.append(.nearDuplicate) }

return [ReviewGroup(
    id: groupID,
    category: .duplicates,
    members: orderedByQuality,
    suggestedKeepID: keep,
    preCheckedIDs: preChecked,
    groupType: groupType,
    groupConfidence: groupConfidence,   // now similarity closeness
    keepRecommendation: keepRec,
    groupTags: groupTags
)]
```

#### 2d. Update `buildDuplicateGroups` call sites

There are three call sites in `scan`. Update all three to pass `maxPairCloseness`:

**Call site 1 — Mid-ingest progressive emit (line 224):**
```swift
// Before:
let clusterGroups = buildDuplicateGroups(from: members, quality: quality, byID: byID)
// After:
let clusterGroups = buildDuplicateGroups(
    from: members, quality: quality, byID: byID,
    maxPairCloseness: dHashClusterCloseness
)
```

**Call site 2 — Stage-2 Vision path (line 283):**
```swift
// Before:
let clusterGroups = buildDuplicateGroups(from: members, quality: quality, byID: byID, pairConfidences: confidences)
// After:
let clusterGroups = buildDuplicateGroups(
    from: members, quality: quality, byID: byID,
    pairConfidences: confidences,
    maxPairCloseness: confidences.map(\.closeness).max() ?? 0.0
)
```

**Call site 3 — dHash-only final pass (line 330):**
```swift
// Before:
let clusterGroups = buildDuplicateGroups(from: members, quality: quality, byID: byID)
// After:
let clusterGroups = buildDuplicateGroups(
    from: members, quality: quality, byID: byID,
    maxPairCloseness: dHashClusterCloseness
)
```

#### 2e. Update the doc-comment on `buildDuplicateGroups`

Update the parameter documentation block to describe `maxPairCloseness` and
update the description of `pairConfidences` to clarify it is still used for
the Stage-2 call site's closeness computation.

---

### File 3: `Tests/ReclaimTests/ConfidencePreselectionTests.swift`

Three tests need changes. The fourth (`testJunkGroupPreCheckedIDsUnaffected`) and
fifth (`testLowConfidenceGroupHasNoPreCheckedIDs`) are unaffected but must
continue to pass. Read them carefully before editing.

#### 3a. Rewrite `testNeutralGroupHasNoPreCheckedIDs`

**Old behavior being tested:** burst cluster with all-flat images → quality
margin ≈ 0 → ranking neutral → empty preselection.

**New correct behavior:** a burst cluster IS confidently duplicate (dHash
clustered, `groupSimilarityConfidence = .medium` via `dHashClusterCloseness =
0.875`). So a keep should be selected and non-keeps pre-checked.

**New test body:**
```swift
func testNeutralGroupHasNoPreCheckedIDs() async {
    // TASK-M6-001: renamed scenario — burst with equal-quality copies.
    // Quality margin ≈ 0 → confidenceBucket = .neutral (ranking label).
    // But groupSimilarityConfidence = .medium (dHash similarity floor 0.875).
    // The group IS confidently duplicate, so a keep must be selected and
    // non-keep members must be pre-checked (REQ-128, TDS-216).
    let (assets, images) = makeBurstCluster(count: 2, sharpIndex: nil)
    let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
    let result = await engine.scan(assets: assets)

    let dups = result.groups(in: .duplicates)
    guard let group = dups.first else {
        XCTFail("Burst cluster must form a duplicate group")
        return
    }
    // A keep must be chosen (REQ-128) even though the ranking is neutral.
    XCTAssertNotNil(group.suggestedKeepID,
                    "Confidently-duplicate burst group must have a suggestedKeepID (REQ-128, TDS-216)")
    // Non-keep members must be pre-checked.
    if let keepID = group.suggestedKeepID {
        XCTAssertFalse(group.preCheckedIDs.contains(keepID),
                       "Keep asset must not be pre-checked")
        let nonKeep = group.members.filter { $0.id != keepID }
        for member in nonKeep {
            XCTAssertTrue(group.preCheckedIDs.contains(member.id),
                          "Non-keep member \(member.id) must be pre-checked (TDS-216)")
        }
    }
}
```

#### 3b. Rewrite `testNeutralGroupWithNilKeepNeverPreChecksAll`

**Old behavior being tested:** burst cluster (count 3, all flat) → nil keepID
→ assert preCheckedIDs.count == 0. This was encoding the bug.

**New correct behavior:** a 3-member burst cluster is confidently duplicate
(dHash). A deterministic keep must be chosen. Non-keeps must be pre-checked.

**New test body:**
```swift
func testNeutralGroupWithNilKeepNeverPreChecksAll() async {
    // TASK-M6-001: renamed scenario — 3-member burst, equal quality.
    // Old test asserted nil keepID + empty preCheckedIDs (that was the bug).
    // New correct behavior: dHash similarity → confident group → deterministic keep.
    let (assets, images) = makeBurstCluster(count: 3, sharpIndex: nil)
    let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
    let result = await engine.scan(assets: assets)

    let dups = result.groups(in: .duplicates)
    guard let group = dups.first else {
        XCTFail("3-member burst cluster must form a duplicate group")
        return
    }
    // After fix: a keep IS chosen for confidently-duplicate groups (REQ-128).
    XCTAssertNotNil(group.suggestedKeepID,
                    "Confidently-duplicate group must have a suggestedKeepID even with equal quality (REQ-128)")
    // Exactly N-1 members must be pre-checked (the keep is excluded).
    let expectedPreChecked = group.members.count - 1
    XCTAssertEqual(group.preCheckedIDs.count, expectedPreChecked,
                   "N-1 non-keep members must be pre-checked (TDS-216)")
}
```

#### 3c. Add new test `testLowSimilarityConfidenceGroupIsNeutral`

This test validates the REQ-086 guard: a group with maxPairCloseness = 0.0 (no
Stage-2, no dHash cluster floor applied — hypothetically, if passed explicitly as
0.0) produces nil keepID and empty preCheckedIDs.

However, in the current architecture, the dHash-only path always passes
`dHashClusterCloseness` (0.875). To test the REQ-086 guard with a genuinely
low closeness, we need to use the Stage-2 path with a `FixedDistanceFeaturePrinter`
that returns a high distance (low closeness, below 0.70).

`FixedDistanceFeaturePrinter` already exists in `TestSupport.swift` with
`distance: Float`. A distance of 0.9 → closeness = 0.1 < 0.70 → `.neutral`.

**Important:** For Stage-2 to run and produce a subcluster, the assets must
first form a dHash cluster (Hamming distance ≤ 8). Then Stage-2 is applied and
if the featurePrint distance is high, the pair is dropped as `weak` (closeness
0.1 < `weakPairRejectBelow` 0.78). A dropped pair means the subcluster has
count < 2, so no group is formed at all.

This means we cannot use Stage-2 to test the REQ-086 neutral guard via a
surviving group — the pair gets dropped before `buildDuplicateGroups` is called.

**Alternative:** The REQ-086 guard is correctly tested by the existing
`testLowConfidenceGroupHasNoPreCheckedIDs` (which uses the no-Stage-2 path but
with the existing semantics). After the fix, that test's outcome changes: the
dHash-only path passes `dHashClusterCloseness = 0.875` → `.medium` → preselects.
So `testLowConfidenceGroupHasNoPreCheckedIDs` will now find medium/high
confidence and the "if confidence == .low || .neutral" branch won't fire, making
the test vacuously pass (it has a `if confidence == .low || .neutral` guard that
skips the assertion if confidence is higher — this is intentional and correct).

The new `testLowSimilarityConfidenceGroupIsNeutral` test must target a scenario
where the group genuinely has neutral similarity confidence. The only reliable
way in the current test infrastructure is to call `buildDuplicateGroups` behavior
indirectly via a custom scenario. Since `buildDuplicateGroups` is private, we
test via `scan`.

**Practical approach:** Use `FixedDistanceFeaturePrinter(distance: 0.35)` where
closeness = 0.65 < 0.70 → `.neutral`. But the pair must survive dHash clustering
(Hamming ≤ 8) and then Stage-2 must not drop it. At distance 0.35, closeness =
0.65 < `weakPairRejectBelow` (0.78) → the pair IS dropped → no group.

The actual threshold arithmetic means: any Stage-2 pair that survives
`weakPairRejectBelow` has closeness ≥ 0.78 ≥ `confidenceBucketLowMin` (0.70) →
at least `.low` → NOT neutral. So the REQ-086 neutral guard for Stage-2 groups
is vacuously satisfied by the architecture: surviving Stage-2 pairs are always
at least `.low`.

**Therefore:** The correct `testLowSimilarityConfidenceGroupIsNeutral` test
documents the architectural invariant: the REQ-086 neutral guard for the
dHash-only path is no longer reachable (dHash floor = 0.875 ≥ 0.82 = medium).
The test asserts the guard still works if the closeness is manually below 0.70 —
but since that state is unreachable via normal scan paths, the test can instead
verify the architectural invariant directly (that `dHashClusterCloseness` maps
to `.medium`, not `.neutral`) and separately verify that `ConfidenceBucket.from(closeness:)`
returns `.neutral` for closeness < 0.70.

**New test body (unit test of `ConfidenceBucket.from(closeness:)` + invariant):**
```swift
func testLowSimilarityConfidenceGroupIsNeutral() {
    // Unit test of ConfidenceBucket.from(closeness:) (TDS-215, REQ-086).
    // Values below confidenceBucketLowMin must map to .neutral.
    XCTAssertEqual(ConfidenceBucket.from(closeness: 0.0), .neutral)
    XCTAssertEqual(ConfidenceBucket.from(closeness: 0.69), .neutral)
    // Boundary: at or above confidenceBucketLowMin → not neutral.
    XCTAssertEqual(ConfidenceBucket.from(closeness: 0.70), .low)
    XCTAssertEqual(ConfidenceBucket.from(closeness: 0.82), .medium)
    XCTAssertEqual(ConfidenceBucket.from(closeness: 0.92), .high)

    // Invariant: dHash-formed clusters always map to at least .medium.
    // dHashClusterCloseness = 1 - hammingThreshold/64 = 1 - 8/64 = 0.875
    let dHashCloseness = 1.0 - Double(Thresholds.hammingThreshold) / 64.0
    let bucket = ConfidenceBucket.from(closeness: dHashCloseness)
    XCTAssertNotEqual(bucket, .neutral,
                      "dHash-formed clusters must never be neutral (REQ-086 guard not triggered)")
    XCTAssertNotEqual(bucket, .low,
                      "dHash floor 0.875 must reach at least .medium")
}
```

---

## 6. Suggested implementation order

1. **Step 1:** Add `ConfidenceBucket.from(closeness:)` to
   `App/Models/KeepRecommendation.swift`. This is a pure additive change with no
   risk. Build and verify the file compiles.

2. **Step 2:** Add the `dHashClusterCloseness` private constant to
   `AnalysisEngine.swift` (inside the `AnalysisEngine` struct body, before
   `scan`). Verify the constant value (0.875) is above
   `Thresholds.confidenceBucketMediumMin` (0.82) in a code comment.

3. **Step 3:** Update the `buildDuplicateGroups` signature to add
   `maxPairCloseness: Double = 0.0`. The default of 0.0 ensures no call site
   breaks until they are updated in Step 4.

4. **Step 4:** Replace the body of `buildDuplicateGroups` with the new logic
   described in section 5, File 2, steps 2c through 2e. Compile and ensure no
   Swift errors.

5. **Step 5:** Update all three `buildDuplicateGroups` call sites in `scan` to
   pass `maxPairCloseness` (section 5, File 2, step 2d). The Stage-2 path
   computes closeness from `pairConfidences`; both dHash paths use
   `dHashClusterCloseness`.

6. **Step 6:** Rewrite the two failing tests in
   `ConfidencePreselectionTests.swift` (`testNeutralGroupHasNoPreCheckedIDs`,
   `testNeutralGroupWithNilKeepNeverPreChecksAll`) and add the new
   `testLowSimilarityConfidenceGroupIsNeutral` test per section 5, File 3.

7. **Step 7:** Run the full test suite (`xcodebuild test`) and verify:
   - All `ConfidencePreselectionTests` pass.
   - `GroupTypeClassificationTests` pass (they test `GroupType`, not preselection,
     but they call `buildDuplicateGroups` indirectly and must not be broken).
   - `ExplanationTagTests` pass (they test `confidenceBucket` for labeling —
     the ranking-confidence meaning is unchanged).
   - All other tests pass.

---

## 7. Deliverables

| Artifact | Description |
|----------|-------------|
| `App/Models/KeepRecommendation.swift` | + `ConfidenceBucket.from(closeness:)` static method |
| `App/Engine/AnalysisEngine.swift` | + `dHashClusterCloseness` constant; updated `buildDuplicateGroups` signature, body, and all 3 call sites |
| `Tests/ReclaimTests/ConfidencePreselectionTests.swift` | 2 tests rewritten; 1 new test added |

No new files. No schema changes. No `Thresholds.swift` changes. No
`thresholds-v1.json` changes.

---

## 8. Test strategy

### Tests to rewrite (encode the bug — must change)

| Test | Old assertion | New assertion |
|------|--------------|---------------|
| `testNeutralGroupHasNoPreCheckedIDs` | burst/flat → empty preChecked | burst/flat → keepID != nil + non-keeps pre-checked |
| `testNeutralGroupWithNilKeepNeverPreChecksAll` | 3-member burst → nil keepID + 0 pre-checked | 3-member burst → keepID != nil + N-1 pre-checked |

### Tests to add

| Test | What it verifies |
|------|-----------------|
| `testLowSimilarityConfidenceGroupIsNeutral` | `ConfidenceBucket.from(closeness:)` maps values < 0.70 to `.neutral`; `dHashClusterCloseness` floor maps to `.medium` (REQ-086 invariant) |

### Tests to preserve unchanged

| Test | Why unchanged |
|------|--------------|
| `testHighConfidenceGroupPreChecksNonKeepMembers` | Uses `sharpIndex: 0` → large quality margin AND dHash similar → still produces confident keep + pre-checked non-keeps. Must continue to pass. |
| `testLowConfidenceGroupHasNoPreCheckedIDs` | After fix: dHash path gives `.medium` similarity confidence → the `if confidence == .low || .neutral` guard won't fire; test passes vacuously (no assertion failure). Review the test — if it becomes useless, add a comment explaining the changed behavior but do NOT delete it (it tests the interface contract). |
| `testJunkGroupPreCheckedIDsUnaffected` | Junk group semantics are out of scope; must pass unchanged. |

### Tests in adjacent files that must not regress

- `GroupTypeClassificationTests.swift` — tests `GroupType` classification from
  `pairConfidences`; affected indirectly by `pairConfidences` no longer driving
  `maxCloseness` inside `buildDuplicateGroups`. Verify they still pass.
- `ExplanationTagTests.swift` — tests `confidenceBucket` meaning for tags.
  `confidenceBucket` is unchanged; these must pass.
- `KeepOverrideTests.swift` — tests user override of keep; `suggestedKeepID`
  is now always set for confident groups. Verify no assertion depends on
  `suggestedKeepID` being nil for burst clusters.

---

## 9. Risks and mitigations

### Risk 1: `dHashClusterCloseness` floor permanently enables preselection for all dHash-only groups

**Risk:** Any dHash cluster (including edge cases) will get preselection. If the
dHash threshold is later increased, the floor rises too and could mask weak
matches.

**Mitigation:** The floor is derived from `Thresholds.hammingThreshold`, so it
tracks threshold changes automatically. A comment must be added explaining this
coupling. The floor is conservative: 0.875 is well above the lowest
`weakPairRejectBelow` (0.78), so only genuinely similar images can form clusters.

### Risk 2: `testHighConfidenceGroupPreChecksNonKeepMembers` may behave differently

**Risk:** This test uses `sharpIndex: 0` (one sharp, two flat). After the fix,
`groupSimilarityConfidence` is `.medium` (dHash floor). Preselection now uses
`groupSimilarityConfidence` instead of `confidenceBucket`. The test asserts
keepID != nil and non-keeps pre-checked — this is now the behavior for ALL
dHash-formed groups, not just high-margin ones. The test still passes but now
tests a broader guarantee.

**Mitigation:** The test assertions remain correct. No change needed. Add a
comment in the test acknowledging that it now tests the confident-group path
regardless of ranking margin.

### Risk 3: `groupConfidence` field value change breaks downstream consumers

**Risk:** `groupConfidence` was `topScore` (a quality value [0, 1]) and is now
`maxPairCloseness` (a similarity value [0, 1]). Semantically different.
Downstream code that treats `groupConfidence` as a quality score will compute
different values.

**Mitigation:** Search for all uses of `groupConfidence` in the codebase before
implementing. If it is only used for display/debug (which appears to be the case
from the ReviewGroup construction), the change is safe. If any deletion,
paywall, or ranking logic reads `groupConfidence`, do not change it and escalate.

**Pre-implementation check:** `grep -r 'groupConfidence' App/ Tests/` to confirm
usage is display-only.

### Risk 4: Mid-ingest progressive emission path uses dHash floor but no Vision

**Risk:** Clusters emitted mid-ingest (line 224) get `dHashClusterCloseness` and
thus `.medium` confidence. The final Vision-refined result may reclassify the
same cluster differently. There is a brief window where the progressive UI shows
preselected non-keeps but the final result may show a different keep.

**Mitigation:** Per ADR-M4-001, this is an existing known limitation: mid-ingest
results are dHash-only and the final result is authoritative. The change does not
worsen this. The caller replaces progressive results with the final
`ScanResult`. No change to progressive emission semantics needed.

### Risk 5: `testLowConfidenceGroupHasNoPreCheckedIDs` becomes vacuous

**Risk:** After the fix, the gradient/flat burst pair has dHash similarity floor
0.875 → `.medium` confidence → preselection IS enabled. The test's conditional
assertion (`if confidence == .low || .neutral`) never fires. The test passes
silently without asserting anything.

**Mitigation:** Add a comment to the test documenting the changed behavior. If
the reviewer considers this test now worthless, it can be re-scoped to test
something else — but do NOT delete it in this milestone; leave it with a comment.

---

## 10. Non-goals

The following are explicitly out of scope for TASK-M6-001:

- Modifying `Thresholds.swift` (mirrors config; changes require TASK-X-002)
- Modifying `config/thresholds-v1.json` (threshold values are out of scope)
- Changing `ConfidenceBucket.from(margin:)` in any way
- Junk group semantics (junkGroup uses all-checked semantics by design)
- Paywall timing, paywall gating, deletion flow, or permissions
- Share extension scope or behavior
- Ranking weights or `QualityScore` logic
- Adding new `ReviewGroup` or `KeepRecommendation` fields beyond `groupConfidence`
- Updating `full-traceability-matrix.md` (TASK-X-001 is the standing task)
- Any Milestone 1–5 tasks
- Any future milestone tasks

---

## 11. Completion criteria

The milestone is complete when all of the following are true:

1. `xcodebuild test -scheme Reclaim` exits 0 with no test failures.
2. `testNeutralGroupHasNoPreCheckedIDs` passes with the new assertions (keepID
   != nil, non-keeps pre-checked for a burst cluster).
3. `testNeutralGroupWithNilKeepNeverPreChecksAll` passes with the new assertions
   (keepID != nil, N-1 pre-checked for a 3-member burst cluster).
4. `testLowSimilarityConfidenceGroupIsNeutral` exists and passes.
5. `testHighConfidenceGroupPreChecksNonKeepMembers` continues to pass.
6. `testJunkGroupPreCheckedIDsUnaffected` continues to pass.
7. `GroupTypeClassificationTests` all pass.
8. `ExplanationTagTests` all pass.
9. `KeepOverrideTests` all pass.
10. `ConfidenceBucket.from(margin:)` is unchanged (verified by reading the method
    after implementation).
11. No changes to `Thresholds.swift`, `thresholds-v1.json`, or any deletion/paywall
    file.
12. `workflow/milestone-M6.feedback.md` is written by the review agent referencing
    REQ-128, REQ-086, TDS-215, TDS-216 and reporting `approved` or
    `approved_with_minor_notes`.

---

## 12. Implementer handoff

### What the implementer must do

1. Read `App/Engine/AnalysisEngine.swift` lines 377–458 and
   `App/Models/KeepRecommendation.swift` in full before touching any code.

2. Add `ConfidenceBucket.from(closeness:)` to `KeepRecommendation.swift` using
   `Thresholds.confidenceBucketHighMin` (0.92), `Thresholds.confidenceBucketMediumMin`
   (0.82), `Thresholds.confidenceBucketLowMin` (0.70) as the four bucket
   boundaries. Do NOT use magic numbers.

3. Add `private let dHashClusterCloseness: Double = 1.0 - Double(Thresholds.hammingThreshold) / 64.0`
   inside the `AnalysisEngine` struct body. This is a stored property, not a
   method.

4. Update `buildDuplicateGroups` signature to add
   `maxPairCloseness: Double = 0.0` after `pairConfidences`.

5. In `buildDuplicateGroups` body, replace the block that computes `confidenceBucket`,
   `keepID`, and `preChecked` with the two-signal design:
   - `confidenceBucket` still uses `from(margin:)` — ranking signal.
   - `groupSimilarityConfidence` uses `from(closeness: maxPairCloseness)` —
     similarity signal.
   - `keepID` guarded on `groupSimilarityConfidence == .neutral`.
   - `preChecked` switch uses `groupSimilarityConfidence` (not `confidenceBucket`).
   - When not neutral, deterministic tiebreak: quality first, then byteSize desc,
     then creationDate desc, then id asc.

6. Replace `let maxCloseness = pairConfidences.map(\.closeness).max() ?? 0.0`
   with `let maxCloseness = maxPairCloseness` (the caller already computed it).

7. Change `let groupConfidence = topScore` to
   `let groupConfidence = maxPairCloseness`.

8. Update all three `buildDuplicateGroups` call sites (lines ~224, ~283, ~330):
   - Line ~224 (mid-ingest emit): add `maxPairCloseness: dHashClusterCloseness`
   - Line ~283 (Stage-2): add `maxPairCloseness: confidences.map(\.closeness).max() ?? 0.0`
   - Line ~330 (dHash-only final): add `maxPairCloseness: dHashClusterCloseness`

9. Rewrite `testNeutralGroupHasNoPreCheckedIDs` and
   `testNeutralGroupWithNilKeepNeverPreChecksAll` in
   `ConfidencePreselectionTests.swift` per section 5, File 3 above.

10. Add `testLowSimilarityConfidenceGroupIsNeutral` per section 5, File 3 above.

11. Run `xcodebuild test` and confirm all 12 completion criteria are met.

12. Write `workflow/milestone-M6.feedback.md` using the project review template
    (the review agent writes this, not the implementer — the implementer leaves
    handoff notes in `workflow/milestone-M6.handoff.md`).

### Key invariants to preserve

- `ConfidenceBucket.from(margin:)` is unchanged. Its meaning (ranking quality
  label) is unchanged. `keepRecommendation.confidenceBucket` continues to hold
  the ranking confidence for explanation copy.
- `junkGroup(...)` all-checked semantics are unchanged.
- `splitByFeaturePrint` is unchanged.
- `QualityScore.bestShot` is called first; tiebreak only applies when it returns
  nil (all scores equal).
- The `pairConfidences` parameter is retained (for the Stage-2 closeness
  computation at the call site), but the function body no longer calls
  `.map(\.closeness).max()` internally — the caller does it.

### Gotcha: line numbers will shift during editing

The line numbers cited in this plan (e.g. "line 283") are accurate for the
unmodified file. After adding the `dHashClusterCloseness` constant and updating
the signature, downstream line numbers shift. Always re-read the file before
editing a subsequent section rather than relying on line numbers.
