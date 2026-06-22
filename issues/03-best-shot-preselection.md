# 03 — Best-shot pre-selection + manual override + running totals

**Type:** AFK

## What to build

Make the review grid actionable. Within each duplicate group, the app scores
each photo and suggests one "best shot" to keep, pre-checking the rest for
deletion. The user can freely toggle any photo's keep/delete state. The screen
shows live running totals across all groups: number of photos marked for
deletion and estimated space to be freed.

Best-shot scoring uses a sharpness metric (Laplacian variance over the engine's
`GrayscaleImage`) plus resolution; highest score is the suggested keep. Scoring
lives in `DedupEngine` so it stays unit-testable.

## Acceptance criteria

- [ ] Each group badges a suggested "best shot" to keep; remaining photos are pre-checked for deletion
- [ ] Tapping any photo toggles its keep/delete state, including overriding the suggested best shot
- [ ] A running total (photo count + estimated bytes reclaimable) updates as selections change
- [ ] Sharpness/best-shot scoring is implemented in `DedupEngine` with unit tests asserting the sharpest fixture wins
- [ ] At least one keep is always retained per group (cannot mark every photo in a group for deletion)

## Blocked by

- 02 — Scan a bucket → see duplicate groups (dHash engine)
