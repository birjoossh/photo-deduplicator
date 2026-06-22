# Milestone M4 Selection

**Milestone:** M4
**Status:** PLAN
**Date:** 2026-06-22
**Planner:** planner-agent

---

## Context

Milestone 4 was reopened after post-M3 verification found requirements marked complete that are
not actually delivered. Each task below closes a specific verified gap documented in
`tds.md` §17 (TDS-201 through TDS-209) and `full-traceability-matrix.md`.

## Selected Tasks

| Task | Description | PRD Refs | TDS Refs |
|---|---|---|---|
| TASK-M4-001 | True progressive scan via sub-batch interleaving during ingest | REQ-024, REQ-125 | TDS-201, TDS-202, TDS-203, TDS-198, TDS-199 |
| TASK-M4-002 | Per-bucket scan-status + estimated reclaimable in bucket browser | REQ-047 | TDS-204 |
| TASK-M4-003 | Retain partial results on scan cancel/interrupt | REQ-118 | TDS-117, TDS-205 |
| TASK-M4-004 | Confidence-aware removal preselection (neutral/low never pre-check) | REQ-050, REQ-086 | TDS-206 |
| TASK-M4-005 | Settings-backed junk-detection toggle, ON by default | REQ-126 | TDS-208 |
| TASK-M4-006 | Incremental home-grid photo loading | REQ-127 | TDS-209 |

## Selection Rationale

All six tasks form the complete M4 task bundle from `TASKS.md`. They share three
structural dependencies:

- TASK-M4-001 changes `AnalysisEngine.scan(...)` and `ScanViewModel`. TASK-M4-003
  also touches `ScanViewModel.cancel()`, so they must be sequenced carefully to
  avoid conflicting edits on the same file.
- TASK-M4-004 changes `AnalysisEngine.buildDuplicateGroups(...)`. The confidence-
  aware preselection change must not accidentally touch the junk path, which uses
  all-checked semantics by design.
- TASK-M4-002 and TASK-M4-006 are independent of the engine layer. M4-002 is
  view + view-model state for the bucket browser; M4-006 is a change to
  `LibraryViewModel.refresh()` and `PhotoKitLibraryService.fetchAssets()`.

## Supersession Note

TASK-M4-001 supersedes TASK-M2-010. The M2-010 implementation delivered the
`onClusterFinalized` callback and the `ScanViewModel.streaming` phase, but emission
is still deferred until after the entire ingest loop completes — all dHash + quality
work runs before `DuplicateClusterer.cluster(...)` is called even once. M4-001
changes the ingest loop itself to interleave sub-batch clustering and emission
during ingest so the first reviewable group can appear well before the full scan
completes (TDS-201).
