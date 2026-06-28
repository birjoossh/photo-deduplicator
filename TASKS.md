# TASKS — Photo Dedup

**Status:** Verified against implementation · **Date:** 2026-06-21
Checkbox = fully done **and** test-covered. Detailed per-task status, evidence, and
gaps (A–G) live in `spec-verification-report.md`. Format is parser-driven
(`scripts/parse_tasks.py`); keep `## Milestone N` headings and
`- [ ] **TASK-...**` task lines intact.

---

## Milestone 1

- [x] **TASK-M1-001** Implement Photos authorization state machine (`REQ-046`, `REQ-059`, `REQ-062`; `TDS-054`–`TDS-058`, `TDS-113`, `TDS-114`, `TDS-171`).
- [x] **TASK-M1-002** Build Year / Month bucket aggregation and browser UI (`REQ-047`, `REQ-063`, `REQ-078`; `TDS-089`, `TDS-090`, `TDS-105`, `TDS-172`).
- [x] **TASK-M1-003** Implement bucket-scoped asset fetch and verify scope isolation (`REQ-048`; `TDS-055`, `TDS-064`, `TDS-068`).
- [x] **TASK-M1-004** Implement screenshot and large-video junk classification (`REQ-066`, `REQ-081`; `TDS-084`–`TDS-088`, `TDS-173`).
- [x] **TASK-M1-005** Build manual review UI with explicit selection / deselection (`REQ-051`, `REQ-087`; `TDS-091`, `TDS-092`, `TDS-118`, `TDS-174`).
- [x] **TASK-M1-006** Implement denied / limited permission UX states and recovery actions (`REQ-060`, `REQ-061`, `REQ-103`; `TDS-124`, `TDS-154`).
- [x] **TASK-M1-007** Add initial release/privacy checklist enforcement for on-device-only behavior (`REQ-006`, `REQ-011`, `REQ-070`; `TDS-003`, `TDS-004`, `TDS-143`–`TDS-146`).
- [x] **TASK-M1-008** Build Photos-style thumbnail grid home screen with Day / Week / Month / Year filters and bucket / individual selection (`REQ-120`, `REQ-121`, `REQ-122`; `TDS-192`, `TDS-193`, `TDS-194`, `TDS-195`).
- [x] **TASK-M1-009** Implement pinch-to-zoom grid density across configured zoom levels (`REQ-123`; `TDS-196`).

## Milestone 2

- [x] **TASK-M2-001** Implement deterministic candidate generation using config-backed heuristics (`REQ-064`, `REQ-117`; `TDS-064`–`TDS-068`, `TDS-100`–`TDS-103`, `TDS-175`).
- [x] **TASK-M2-002** Implement similarity scoring with versioned thresholds (`REQ-041`, `REQ-064`; `TDS-069`–`TDS-073`, `TDS-188`).
- [x] **TASK-M2-003** Implement stable group formation rules (`REQ-049`, `REQ-079`; `TDS-074`–`TDS-078`, `TDS-176`).
- [x] **TASK-M2-004** Implement best-shot ranking with neutral fallback (`REQ-025`, `REQ-043`, `REQ-080`, `REQ-104`; `TDS-079`–`TDS-083`, `TDS-150`, `TDS-177`).
- [x] **TASK-M2-005** Add explanation-tag model and review copy support (`REQ-089`, `REQ-107`, `REQ-119`; `TDS-039`, `TDS-044`, `TDS-124`).
- [x] **TASK-M2-006** Build delete-summary view model with selected counts and reclaimable bytes (`REQ-026`, `REQ-044`, `REQ-052`, `REQ-082`; `TDS-093`, `TDS-119`, `TDS-178`).
- [x] **TASK-M2-007** Define large-group UX defaults including collapsed / expanded and keep-all decisions (`REQ-108`, `REQ-109`; `TDS-089`, `TDS-091`, `TDS-118`).
- [x] **TASK-M2-008** Establish minimum device performance targets and baseline profiling (`REQ-106`, `REQ-110`; `TDS-105`–`TDS-112`).
- [x] **TASK-M2-009** Allow keep-override at the accept / summary stage within duplicate groups (`REQ-124`; `TDS-197`, `TDS-091`, `TDS-092`).
- [x] **TASK-M2-010** Emit progressive per-cluster scan results to avoid blank-screen waits (`REQ-125`; `TDS-198`, `TDS-199`, `TDS-200`).

## Milestone 3

- [x] **TASK-M3-001** Implement deletion orchestration with explicit confirmation and success handling (`REQ-053`, `REQ-054`, `REQ-055`, `REQ-085`, `REQ-088`, `REQ-099`, `REQ-100`; `TDS-094`–`TDS-099`, `TDS-123`, `TDS-179`).
- [x] **TASK-M3-002** Implement freemium quota tracking and entitlement model (`REQ-069`, `REQ-084`, `REQ-091`, `REQ-092`, `REQ-093`; `TDS-020`, `TDS-049`–`TDS-053`, `TDS-151`, `TDS-180`).
- [x] **TASK-M3-003** Implement paywall timing at pre-delete summary only (`REQ-095`, `REQ-096`, `REQ-097`; `TDS-119`, `TDS-120`, `TDS-131`, `TDS-132`).
- [x] **TASK-M3-004** Implement Photos share extension handoff and scoped review flow (`REQ-045`, `REQ-056`, `REQ-057`, `REQ-058`, `REQ-068`, `REQ-083`; `TDS-008`, `TDS-057`, `TDS-153`, `TDS-181`, `TDS-190`).
- [x] **TASK-M3-005** Add privacy-preserving observability events and dimensions (`REQ-028`–`REQ-040`; `TDS-125`–`TDS-145`, `TDS-182`).
- [x] **TASK-M3-006** Validate extension/runtime budgets and tune large-library performance (`REQ-102`; `TDS-107`, `TDS-108`, `TDS-112`, `TDS-164`).
- [x] **TASK-M3-007** Run release-readiness pass against PRD/TDS checklists (`REQ-116`, `REQ-118`; `TDS-165`–`TDS-191`).

## Milestone 4

Reopened after post-M3 verification found requirements marked complete that are not
actually delivered (see `tds.md` §17 and `full-traceability-matrix.md` M4 index).

- [x] **TASK-M4-001** Emit progressive results during ingest by interleaving clustering with `streaming.ingest_sub_batch_size` sub-batches so the first reviewable groups appear well before full-scope ingest completes; finalize clusters deterministically and burst-safe (`REQ-024`, `REQ-125`; `TDS-201`, `TDS-202`, `TDS-203`, `TDS-198`, `TDS-199`). Supersedes `TASK-M2-010`.
- [x] **TASK-M4-002** Show per-bucket scan-status and estimated reclaimable space (distinct from total size) in the bucket browser (`REQ-047`; `TDS-204`).
- [x] **TASK-M4-003** Retain and present partial results on scan cancel/interrupt under the partial/interrupted contract instead of discarding them (`REQ-118`; `TDS-117`, `TDS-205`).
- [x] **TASK-M4-004** Make removal preselection confidence-aware so neutral / low-confidence groups never pre-check removals (and never pre-check all members) (`REQ-050`, `REQ-086`; `TDS-206`).
- [x] **TASK-M4-005** Add a Settings-backed config toggle for screenshot / large-video junk detection that stays ON by default (preserving `REQ-066`/`REQ-081`) and produces no junk groups when the user turns it off (`REQ-126`; `TDS-208`).
- [x] **TASK-M4-006** Load the home thumbnail grid incrementally so photos appear as they are fetched instead of after the full-library fetch completes (`REQ-127`; `TDS-209`).

## Milestone 5

New §16 user-feedback requirements (`REQ-128`–`REQ-131`, prd.md §16, tds.md §18).
`REQ-128` (accept the best copy by default) is verified already satisfied by M4
confidence-aware preselection (`TDS-206`, `TDS-210`) and carries no new task — only
the existing regression-guard coverage (`ConfidencePreselectionTests`,
`KeepOverrideTests`).

- [x] **TASK-M5-001** Make time buckets foldable so tapping a bucket header toggles expand/collapse, presentation-only and without altering selection, analysis, or aggregation (`REQ-129`; `TDS-211`, `TDS-192`, `TDS-193`, `TDS-195`, `TDS-196`).
- [x] **TASK-M5-002** Add a persistent per-bucket library-metadata cache that hydrates the browser on launch and reconciles incrementally against PhotoKit (add/remove/modify diff) instead of full re-fetch; keep it distinct from the per-asset `AnalysisCache` (`REQ-130`; `TDS-212`, `TDS-059`–`TDS-063`, `TDS-110`, `TDS-194`).
- [x] **TASK-M5-003** Move library fetch, reconciliation, aggregation, and thumbnail decode off the main actor so the app stays responsive while loading (no main-thread block beyond one frame); honor cancellation (`REQ-131`; `TDS-213`, `TDS-111`, `TDS-194`, `TDS-209`).

## Milestone 6

Reopened after a user report (2026-06-23) that `REQ-128` ("accept the best copy by
default") does not work — the user must manually select a copy to keep. Verification
traced it to preselection being gated on the best-shot ranking margin instead of the
group's duplicate-similarity confidence (see `tds.md` §19 and the M6 index in
`full-traceability-matrix.md`). Supersedes the `TDS-210` "already satisfied" claim.

- [x] **TASK-M6-001** Gate removal preselection and the default kept copy on the group's similarity/duplicate confidence (not the quality-ranking margin): a confidently-duplicate group of similar-quality copies must default to keeping one deterministic copy and pre-checking the rest, while genuinely low-similarity-confidence groups keep the `REQ-086` neutral guard; correct the tests that encoded the bug (`REQ-128`, `REQ-050`, `REQ-086`; `TDS-215`, `TDS-216`, `TDS-009`, `TDS-038`, `TDS-083`, `TDS-104`, `TDS-191`, `TDS-206`). Supersedes the `TDS-210` assessment of `REQ-128`.

## Cross-Cutting Tasks

- [x] **TASK-X-001** Keep `full-traceability-matrix.md` updated when requirements change.
- [x] **TASK-X-002** Treat changes to `config/thresholds-v1.json` as behavior changes requiring fixture review.
- [x] **TASK-X-003** Expand `fixtures/manifest.json` with real test assets and expected outputs.
- [x] **TASK-X-004** Add ADRs for threshold changes, ranking-signal changes, or scope changes.
