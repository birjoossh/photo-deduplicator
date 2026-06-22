# Implementation Plan — Photo Dedup

**Status:** Draft · **Date:** 2026-06-21

---

## Traceability Matrix

| PRD Requirement | TDS Requirement(s) | Owning area | Milestone | Notes |
|---|---|---|---|---|
| REQ-011 On-device analysis | TDS-003, TDS-004, TDS-143, TDS-146 | Core engine / privacy | M1-M3 | Must be preserved across all features. |
| REQ-045 Share-sheet entry | TDS-008, TDS-057, TDS-153, TDS-181, TDS-190 | Share extension | M3 | Scope isolation is critical. |
| REQ-050 Best-shot suggestion | TDS-079 to TDS-083, TDS-150, TDS-177 | Ranking engine | M2 | Keep recommendation must degrade to neutral safely. |
| REQ-052 Delete summary | TDS-089 to TDS-093, TDS-155, TDS-178 | Review projection | M2 | Summary precedes paywall or delete. |
| REQ-065 Overridable review grid | TDS-091, TDS-092, TDS-118, TDS-174 | Review UI | M1 | Override must be first-class, not bolted on. |
| REQ-066 Junk classes in v1 | TDS-084 to TDS-088, TDS-173 | Junk classifier | M1 | Screenshots and large videos only in v1. |
| REQ-067 Batch delete with safety messaging | TDS-094 to TDS-099, TDS-156, TDS-179 | Deletion orchestrator | M3 | Must preserve Recently Deleted messaging. |
| REQ-084 Deterministic freemium gating | TDS-020, TDS-049, TDS-151, TDS-180 | Monetization | M3 | Quota logic must be testable. |
| REQ-085 Explicit delete confirmation | TDS-005, TDS-096 to TDS-099 | Deletion orchestrator | M3 | No bypass path allowed. |
| REQ-103 Limited permission reduces coverage | TDS-056, TDS-113, TDS-114, TDS-154 | Authorization / UX | M1 | Needs explicit UX copy and fallback. |
| REQ-116 Acceptance mirrored in tests | TDS-165 to TDS-170, TDS-187 to TDS-191 | QA / architecture | M1-M3 | Maintained throughout delivery. |
| REQ-120/121/122/123 Photos-style browser, filters, selection, zoom | TDS-192 to TDS-196, TDS-172 | Bucket browser / Review UI | M1 | Lazy grid must stay memory-bounded; density is presentation-only. |
| REQ-124 Keep-override at accept | TDS-197, TDS-091, TDS-092, TDS-083 | Ranking / Review UI | M2 | Grouping unchanged when only keep choice changes. |
| REQ-125 Progressive scan results | TDS-198 to TDS-200, TDS-108 | Pipeline / Review UI | M2 | Emit per finalized cluster; keep final set deterministic. |

## Milestone 1 Tasks

### Authorization and asset scope
- Implement Photos permission state machine for full, limited, and denied access.
- Build scoped asset fetcher for full-library and share-extension inputs.
- Add tests for scope isolation and permission downgrade behavior.

### Buckets and junk review
- Build Year / Month bucket aggregation with counts and placeholder reclaim estimates.
- Implement screenshot detection and large-video classification.
- Build first-pass review UI that supports manual selection and deselection.

### Home browser, selection, and density (REQ-120–123)
- Build an Apple Photos–style lazy thumbnail grid as the home screen, backed by memory-bounded, cancellable thumbnail loading.
- Add Day / Week / Month / Year time-bucket filters with deterministic aggregation (extends Year/Month bucketing).
- Add a selection model for select-all-in-bucket and per-asset selection with an always-visible selected count; selection persists across granularity and zoom changes.
- Add pinch-to-zoom grid density using the zoom levels in `config/thresholds-v1.json` → `presentation` (presentation-only; never alters selection or analysis).

### Milestone 1 exit criteria
- User can authorize, browse buckets, inspect screenshot / large-video candidates, and manually select assets.
- No duplicate similarity engine required yet.
- Permission and empty-state UX paths are implemented.

## Milestone 2 Tasks

### Similarity pipeline
- Implement candidate generation with deterministic config-backed heuristics.
- Implement pairwise similarity scoring and threshold configuration surface.
- Build stable group formation rules and group IDs.
- Emit progressive per-cluster results (REQ-125): surface each group as its cluster/sub-batch finalizes rather than at full-scope completion; sub-batch size + emit cadence from `config` → `streaming`; final result set must stay deterministic.

### Ranking and summary
- Implement best-shot ranking independent from group membership.
- Add neutral recommendation fallback when no clear winner exists.
- Build delete-summary view model with selected count and reclaimable bytes.
- Support keep-override at the accept/summary stage (REQ-124): user can change the kept asset within a duplicate group; deletion set re-derives; keep-at-least-one preserved; grouping unchanged.

### Milestone 2 exit criteria
- App can generate reviewable duplicate / near-duplicate groups.
- Each group exposes keep recommendation or neutral state.
- Summary state is complete enough to support future paywall and delete execution.

## Milestone 3 Tasks

### Delete and monetize
- Implement deletion orchestration against Photos APIs.
- Add free delete quota, entitlement state, and paywall gating logic.
- Ensure summary → paywall → delete flow is deterministic and test-covered.

### Share extension and telemetry
- Implement share-extension launch, scoped analysis handoff, and result display.
- Add privacy-preserving local event instrumentation.
- Run performance tuning for large buckets and extension-constrained sessions.

### Milestone 3 exit criteria
- Main app and extension can complete end-to-end cleanup.
- Freemium logic works consistently.
- Observability, performance baselines, and safety flows are in place.

## Immediate Follow-ups

1. Create a versioned threshold config file, for example `Config/SimilarityThresholds.swift` or `thresholds-v1.json`.
2. Add explanation-tag enums for keep recommendations and junk classification rationale.
3. Create a test-case fixture set representing bursts, edits, screenshots, large videos, and low-confidence groups.
4. Add a lightweight architecture decision record for any threshold or ranking-signal changes.
5. Add `presentation` (grid zoom levels, default density, bucket granularities) and `streaming` (progressive emit cadence, ingest sub-batch size) sections to the versioned config surface; treat changes as behavior changes.
6. Add fixtures + integration coverage for Day/Week/Month/Year bucketing, bucket/individual selection, keep-override at accept, and progressive (incremental) result emission.
