# Milestone M2 Selection

**Milestone:** M2  
**Status:** PLAN  
**Date:** 2026-06-21  
**Produced by:** planner-agent

---

## Selected Tasks

| Task | Title | Requirement References |
|---|---|---|
| TASK-M2-001 | Implement deterministic candidate generation using config-backed heuristics | `REQ-064`, `REQ-117`; `TDS-064`–`TDS-068`, `TDS-100`–`TDS-103`, `TDS-175` |
| TASK-M2-002 | Implement similarity scoring with versioned thresholds | `REQ-041`, `REQ-064`; `TDS-069`–`TDS-073`, `TDS-188` |
| TASK-M2-004 | Implement best-shot ranking with neutral fallback | `REQ-025`, `REQ-043`, `REQ-080`, `REQ-104`; `TDS-079`–`TDS-083`, `TDS-150`, `TDS-177` |
| TASK-M2-005 | Add explanation-tag model and review copy support | `REQ-089`, `REQ-107`, `REQ-119`; `TDS-039`, `TDS-044`, `TDS-124` |
| TASK-M2-007 | Define large-group UX defaults including collapsed/expanded and keep-all decisions | `REQ-108`, `REQ-109`; `TDS-089`, `TDS-091`, `TDS-118` |
| TASK-M2-008 | Establish minimum device performance targets and baseline profiling | `REQ-106`, `REQ-110`; `TDS-105`–`TDS-112` |
| TASK-M2-009 | Allow keep-override at the accept/summary stage within duplicate groups | `REQ-124`; `TDS-197`, `TDS-091`, `TDS-092` |
| TASK-M2-010 | Emit progressive per-cluster scan results to avoid blank-screen waits | `REQ-125`; `TDS-198`, `TDS-199`, `TDS-200` |

## Already-Done Tasks in M2 (excluded from selection)

- **TASK-M2-003** Stable group formation rules (`REQ-049`, `REQ-079`; `TDS-074`–`TDS-078`, `TDS-176`) — implemented and marked `[x]` in `TASKS.md`.
- **TASK-M2-006** Delete-summary view model with selected counts and reclaimable bytes (`REQ-026`, `REQ-044`, `REQ-052`, `REQ-082`; `TDS-093`, `TDS-119`, `TDS-178`) — implemented and marked `[x]` in `TASKS.md`.

## Selection Rationale

These eight tasks constitute the remaining incomplete work of Milestone 2 as declared in `TASKS.md`. The group forms a coherent body of work: candidate generation and similarity scoring (TASK-M2-001, TASK-M2-002) provide the raw signal; best-shot ranking (TASK-M2-004) and explanation tags (TASK-M2-005) provide per-group recommendations and trust copy; large-group UX (TASK-M2-007) and performance baselines (TASK-M2-008) establish the UX and device contracts; keep-override (TASK-M2-009) and progressive emission (TASK-M2-010) are firm contracts added to TDS-197–TDS-200 that must ship before M2 can be considered done.

All tasks are bounded to the active milestone and do not overlap with M3 (deletion orchestration, paywall, share extension, observability) or any future milestone work.
