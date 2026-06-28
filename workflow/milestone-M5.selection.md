# Milestone M5 Selection

Selected milestone: M5

## Selected tasks

- TASK-M5-001: Make time buckets foldable so tapping a bucket header toggles expand/collapse, presentation-only and without altering selection, analysis, or aggregation (`REQ-129`; `TDS-211`, `TDS-192`, `TDS-193`, `TDS-195`, `TDS-196`).
- TASK-M5-002: Add a persistent per-bucket library-metadata cache that hydrates the browser on launch and reconciles incrementally against PhotoKit (add/remove/modify diff) instead of full re-fetch; keep it distinct from the per-asset `AnalysisCache` (`REQ-130`; `TDS-212`, `TDS-059`–`TDS-063`, `TDS-110`, `TDS-194`).
- TASK-M5-003: Move library fetch, reconciliation, aggregation, and thumbnail decode off the main actor so the app stays responsive while loading (no main-thread block beyond one frame); honor cancellation (`REQ-131`; `TDS-213`, `TDS-111`, `TDS-194`, `TDS-209`).

## Rationale

- First incomplete eligible milestone in TASKS.md order.
- Tasks remain bounded to the current milestone for deterministic execution.
