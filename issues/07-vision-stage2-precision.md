# 07 — Near-dup precision: Vision Stage-2 confirmation

**Type:** AFK

## What to build

Reduce false-positive groupings. After the cheap dHash clustering (Stage 1), run
a precise confirmation pass *within each cluster only* using Vision feature
prints (`VNGenerateImageFeaturePrintRequest` + `computeDistance`). Split clusters
whose members exceed a feature-print distance threshold, so visually distinct
photos that happened to hash-collide are separated.

Keeping Vision scoped to candidate clusters (not the whole library) bounds its
cost. Calibrate the Hamming and feature-print thresholds against fixture image
sets and centralize them as tunable constants.

## Acceptance criteria

- [ ] Vision feature prints are computed only for assets already in a Stage-1 cluster
- [ ] Clusters are split when intra-cluster feature-print distance exceeds the threshold
- [ ] Measured false-positive groupings drop on a labelled fixture set versus dHash-only
- [ ] Hamming threshold, time window, and feature-print distance are centralized tunable constants
- [ ] Feature prints are cached (reused by the incremental re-scan in issue 05 where present)

## Blocked by

- 02 — Scan a bucket → see duplicate groups (dHash engine)
