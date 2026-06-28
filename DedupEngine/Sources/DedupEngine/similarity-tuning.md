# Plan — Similarity Tuning: Design Doc + Engine Refactor

## Context

Duplicate detection runs on fixed thresholds baked into `config/thresholds-v1.json`
and mirrored as `static` constants in `DedupEngine/Sources/DedupEngine/Thresholds.swift`.
Users have no control over what counts as "similar" (REQ-004, REQ-104). We want to
eventually expose an intuitive **Match sensitivity** slider (+ advanced controls), but
the engine cannot support it today: `AnalysisEngine.scan()` is one monolithic pass that
reads `Thresholds.*` statics directly in ~8 places, and there is **no way to re-group
cached work with different thresholds** — every change would require a full re-scan
(re-decode + re-hash + re-print).

This deliverable is two things, decided with the user:
1. **A committed design document** for the user-facing controls, knob mapping, governance fit, and UX.
2. **The prerequisite engine refactor** that makes a future slider cheap and honest:
   thread an `EffectiveThresholds` value object through grouping, and split the pipeline
   into an expensive **analyze** phase (cacheable, threshold-independent) and a cheap
   **group** phase (threshold-dependent, re-runnable). **No UI in this deliverable.**

The hard regression guarantee: at the default threshold bundle, output is **byte-identical**
to today (every existing engine test must pass unchanged).

## What actually controls "similar" today (verified)

| Knob (`Thresholds.swift`) | Default | Where consumed | Effect |
|---|---|---|---|
| `hammingThreshold` (=`burstNeighborDistance`) | 8/64 | `DuplicateClusterer.cluster` (already a param) + `dHashClusterCloseness` floor | Stage-1 master radius |
| `timeWindow` | 120 s | `DuplicateClusterer.cluster` (param) + progressive-emit logic in `scan` | Group time gate |
| `clusterLinkMin` | 0.88 | `splitByFeaturePrint` (static read) | Stage-2 Vision link bar |
| `weakPairRejectBelow` / `nearDuplicateMin` / `exactDuplicateMin` | 0.78 / 0.91 / 0.985 | `PairConfidence.classify` (static), `buildDuplicateGroups` (static) | classification + group type |
| `largeVideoBytes` | 100 MB | `scan` junk pass (static, x2) | Large-video junk |
| `ui_confidence_buckets.*` | 0.92/0.82/0.70 | `ConfidenceBucket.from(closeness:)` → preselection gate (TDS-215/216) | M6 auto-select |

Confirmed reusable infrastructure (do **not** reinvent):
- `DuplicateClusterer.cluster(_, hammingThreshold:, timeWindow:)` already takes these as params.
- `VisionFeaturePrinter` already supports `seed: [String: Data]` (init) and `exportedPrints() -> [String: Data]`, and `AnalysisCache` already persists `featurePrintData`. So Vision prints can be re-used across a re-group **without decoding images** — the print infra exists; we just need to retain and re-feed it.
- `AnalysisCache.cached(for:)` already reuses dHash + quality when `modificationDate` matches.

Confirmed **dead config** (referenced only in `Thresholds.swift`, `config`, `specs`, and
`SimilarityThresholdTests` — never read by pipeline code): `prefilterSimilarityMin` (0.72),
`maxCandidatePairsPerAsset` (40). A "prefilter" slider would have no effect → **excluded**
from this work. Wiring TDS-064–068 is a separate engine task, not part of this.

## The refactor (the substance)

### Shape of the change

```mermaid
flowchart TD
  subgraph TODAY["scan() — monolithic, reads Thresholds.* statics"]
    A1[ingest: dHash + quality<br/>cache-backed] --> A2[cluster + Vision split<br/>+ buildDuplicateGroups + junk] --> A3[ScanResult]
  end

  subgraph AFTER["refactored"]
    B1["analyze(assets) → AnalyzedLibrary<br/>(fingerprints, quality, byID,<br/>exportedPrints) — EXPENSIVE, cacheable,<br/>threshold-INDEPENDENT"]
    B2["group(AnalyzedLibrary, EffectiveThresholds)<br/>→ ScanResult — CHEAP, threshold-DEPENDENT,<br/>re-runnable, seeds printer from prints"]
    B1 --> B2
    B2 -. "future slider calls only this" .-> B2
  end

  TODAY -. preserved as<br/>scan() = analyze + group(.default) .-> AFTER
```

### Step 1 — `EffectiveThresholds` value object (App layer)
New struct (App side, since `AnalysisEngine` is App-layer and already references both
engine + UI thresholds). Holds the grouping-relevant values:
`hammingThreshold, timeWindow, clusterLinkMin, weakPairRejectBelow, nearDuplicateMin,
exactDuplicateMin, largeVideoBytes`, plus a computed `dHashClusterCloseness =
1 - hammingThreshold/64`.

- `static let `default`` resolves **each field from the existing `Thresholds.*` constant**
  (no new magic numbers — governance, TDS-103). This is the regression anchor.
- Add a `resolve(masterPosition:advanced:) -> EffectiveThresholds` resolver stub later
  (UI work); for now only `.default` is needed. Document the master-slider interpolation
  table in the design doc, not in code.

### Step 2 — Thread it through grouping (replace static reads)
In `App/Engine/AnalysisEngine.swift`, replace direct `Thresholds.*` reads in the
**grouping** code paths with an injected `EffectiveThresholds`:
- `buildDuplicateGroups` — `exactDuplicateMin` (group type), preselection gate.
- `splitByFeaturePrint` — `clusterLinkMin`.
- `PairConfidence.classify` — currently `static` reading `weakPairRejectBelow`/`exactDuplicateMin`;
  change to take the thresholds (or an instance), keeping a `.default` convenience for tests.
- `dHashClusterCloseness` — derive from `thresholds.hammingThreshold`, not the static.
- junk pass — `largeVideoBytes` from thresholds.
- Cluster calls (`DuplicateClusterer.cluster`) — pass `thresholds.hammingThreshold` / `timeWindow`.

Leave `ConfidenceBucket.from(closeness:)` bucket mins **fixed** for now — the auto-select
gate (TDS-215/216) is UI-tier and out of this deliverable; threading it is noted as a
follow-up in the design doc so we don't perturb M6 preselection semantics.

### Step 3 — Split into `analyze` + `group`, keep `scan` as a thin composition
- New `struct AnalyzedLibrary: Sendable` — retained ingest output: `fingerprints: [AssetFingerprint]`,
  `quality: [String: Double]`, `assets: [AssetSummary]` (for `byID` + junk), and
  `exportedPrints: [String: Data]` (from `VisionFeaturePrinter.exportedPrints()`).
- New `func analyze(assets:isCancelled:progress:) async -> AnalyzedLibrary` — the existing
  ingest loop (cache reuse + dHash + quality). Expensive, threshold-independent.
- New `func group(_ analyzed: AnalyzedLibrary, thresholds: EffectiveThresholds = .default,
  junkDetectionEnabled: Bool = true) async -> ScanResult` — the post-ingest tail (final
  `cluster` → `splitByFeaturePrint` → `buildDuplicateGroups` → junk). **Seeds a
  `VisionFeaturePrinter` from `analyzed.exportedPrints`** so re-grouping decodes no images
  and generates no new prints (only cheap `computeDistance` over cached prints). This is the
  method a future slider re-invokes.
- **Preserve `scan(...)` exactly** (signature, progressive `onClusterFinalized` streaming,
  TDS-199/200/202 finalization). Lowest-risk approach: keep `scan`'s body intact but
  (a) route all its threshold reads through `EffectiveThresholds.default`, and (b) add an
  **optional** `onAnalyzed: (@Sendable (AnalyzedLibrary) -> Void)? = nil` param fired at the
  end so `ScanViewModel` can capture the analyzed library for later re-grouping. Additive →
  existing callers (`ScanViewModel`, `AnalysisEngineTests`) compile unchanged. (Full
  unification of `scan` = `analyze`+`group` is deferred to avoid disturbing the mid-ingest
  progressive path.)

### Step 4 — Design document
New `specs/similarity-tuning-design.md` (sits beside existing `specs/thresholds-v1.md`),
containing the refined design from the draft:
- Recommended controls: **Master "Match sensitivity"** slider + collapsible **Advanced**
  (time window, near-dup sensitivity, auto-select gate, large-video size). Live readout
  (`N groups · ~X GB`), debounced live apply, default detent == today.
- The master-slider interpolation table (strict↔loose bundle for hamming / near-dup / floor),
  with endpoints sourced from a proposed `tuning_ranges` block in `thresholds-v1.json`
  (governance: override layer, not baseline edits — TDS-100–104). Schema sketched, not yet added.
- How it maps onto `EffectiveThresholds` + `group(...)` (this refactor) and `AppSettings`
  persistence (mirroring `junkDetectionEnabled`).
- Explicit exclusion of `prefilterSimilarityMin` (dead config) with the "wire-it-first" alternative.
- Out of scope: per-group manual overrides, ML/signal swaps, junk *logic* changes.
- Follow-up tasks for the UI tier: `tuning_ranges` config + ADR, `AppSettings` slider value,
  `ConfidenceBucket` thresholding for auto-select, slider host in `GroupReviewView`
  (near `runningTotalBar`; `reviewVM` already exposes `totalReclaimableBytes` for the readout),
  and a debounced `regroup` call in `ScanViewModel` over the captured `AnalyzedLibrary`.

## Critical files

- **New** `specs/similarity-tuning-design.md` — the design document (Step 4).
- **New** `App/Support/EffectiveThresholds.swift` (or co-located in `AppConfig.swift`) — value object + `.default` (Step 1).
- `App/Engine/AnalysisEngine.swift` — thread `EffectiveThresholds`, add `AnalyzedLibrary`, `analyze`, `group`, `onAnalyzed` (Steps 2–3). The bulk of the work.
- `Tests/ReclaimTests/AnalysisEngineTests.swift` — new tests (below).
- Untouched: `Thresholds.swift` (stays the source of `.default` values), `config/thresholds-v1.json`, `TASKS.md`, ranking logic. No `Thresholds` constant values change → governance/behavior preserved.

## Verification

- **Regression (critical):** `EffectiveThresholds.default` field-by-field equals the
  corresponding `Thresholds.*` constant; full existing `AnalysisEngineTests` +
  `SimilarityThresholdTests` pass unchanged (scan output identical at default).
- **Equivalence:** `group(analyze(assets), thresholds: .default)` produces the same
  `ScanResult.groups` as `scan(assets:)` for a fixture (composition is faithful).
- **Monotonicity:** on a fixture, `group(..., looser).groups.count >= group(..., default).count >= group(..., strict).count`.
- **Cheap re-group:** `group(...)` over an `AnalyzedLibrary` seeded with `exportedPrints`
  triggers **zero** thumbnail loads and **zero** new feature-print generations (assert the
  injected `loadImage`/thumbnail closures' call counts are 0).
- **Determinism (TDS-068/199):** same `AnalyzedLibrary` + same thresholds → identical `ScanResult` across runs.
- Build/test: `xcodebuild test -project Reclaim.xcodeproj -scheme Reclaim -destination 'platform=iOS Simulator,name=iPhone 15 Pro'` and `swift test` in `DedupEngine/`.

## Process

- Branch off `main` (currently on `main`); open a **draft PR** when done.
- Respect CLAUDE.md safety rules: cite REQ/TDS in the design doc, do not alter ranking/
  deletion/paywall/threshold *values*, do not restructure `TASKS.md`.