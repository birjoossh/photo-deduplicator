# Test Fixtures Spec — Photo Dedup

**Status:** Draft · **Date:** 2026-06-21

---

## Purpose

This file defines the minimum fixture library needed to validate grouping, ranking, junk classification, and deletion safety behavior.

## Fixture Categories

### 1. Exact duplicates
- Same image bytes saved multiple times.
- Same image with metadata differences only.
- Same screenshot saved from multiple sources.

### 2. Near-duplicate clusters
- Burst sequence with slight expression and framing changes.
- Near-identical shots with small exposure variation.
- Edited copy versus original.
- Cropped version versus original.

### 3. Low-confidence groups
- Similar scene but materially different best-photo candidates.
- Two photos too close to call on quality.
- Weakly connected chain that should split into two groups.

### 4. Junk classes
- Screenshots.
- Marked-up screenshots.
- Large videos above threshold.
- Videos below threshold that should not be junk.

### 5. Boundary cases
- Assets across month boundaries.
- Missing size metadata.
- Limited-library scope.
- Share-extension scoped subset.
- Large group with more than 20 members.

### 6. Browser, selection & progressive review (REQ-120–125)
- Assets spanning multiple Days, Weeks, Months, and Years for granularity aggregation (REQ-121 / TDS-193).
- A bucket used to verify select-all vs individual selection and selected-count stability across granularity/zoom changes (REQ-122 / TDS-195).
- A duplicate group where the user overrides the suggested keep at the accept stage; expected deletion set must update and retain ≥1 keep (REQ-124 / TDS-197).
- A large scope with several independent clusters to verify progressive emission: each cluster appears only once finalized, and the fully-streamed result equals the batch result (REQ-125 / TDS-198–200).

## Expected Fixture Metadata

Each fixture set should declare:
- Fixture ID.
- Asset IDs.
- Expected group IDs.
- Expected group type.
- Expected keep recommendation or neutral state.
- Expected junk classification where relevant.
- Expected reclaimable bytes for selection tests.
- Notes explaining why the case exists.

## Suggested Directory Layout

```text
Fixtures/
  exact-duplicates/
  near-duplicates/
  low-confidence/
  junk/
  boundary/
```

## Minimum Assertions

- Candidate generation remains deterministic.
- Group membership is stable for a fixed threshold version.
- Ranking emits neutral when winner margin is insufficient.
- Junk classification does not leak into unsupported categories.
- Share-extension scope never widens beyond provided assets.
- Delete summary count and reclaimable bytes match selected assets.
- Day/Week/Month/Year aggregation is deterministic and excludes empty buckets.
- Keep-override at accept re-derives the deletion set and preserves keep-at-least-one.
- Progressive emission is deterministic: the streamed result set equals the non-streamed batch result for the same input + threshold version.
