# Milestone M1 Plan

## Milestone

- Milestone ID: M1
- Status target: Plan complete, ready for implementation handoff.
- Source of truth: `TASKS.md`, `prd.md`, `tds.md`, `implementation-plan.md`, `full-traceability-matrix.md`. 

## Scope

- **TASK-M1-001** Implement Photos authorization state machine (`REQ-046`, `REQ-059`, `REQ-062`; `TDS-054`–`TDS-058`, `TDS-113`, `TDS-114`, `TDS-171`).
- **TASK-M1-002** Build Year / Month bucket aggregation and browser UI (`REQ-047`, `REQ-063`, `REQ-078`; `TDS-089`, `TDS-090`, `TDS-105`, `TDS-172`).
- **TASK-M1-003** Implement bucket-scoped asset fetch and verify scope isolation (`REQ-048`; `TDS-055`, `TDS-064`, `TDS-068`).
- **TASK-M1-004** Implement screenshot and large-video junk classification (`REQ-066`, `REQ-081`; `TDS-084`–`TDS-088`, `TDS-173`).
- **TASK-M1-005** Build manual review UI with explicit selection / deselection (`REQ-051`, `REQ-087`; `TDS-091`, `TDS-092`, `TDS-118`, `TDS-174`).
- **TASK-M1-006** Implement denied / limited permission UX states and recovery actions (`REQ-060`, `REQ-061`, `REQ-103`; `TDS-124`, `TDS-154`).
- **TASK-M1-007** Add initial release/privacy checklist enforcement for on-device-only behavior (`REQ-006`, `REQ-011`, `REQ-070`; `TDS-003`, `TDS-004`, `TDS-143`–`TDS-146`).
- **TASK-M1-008** Build Photos-style thumbnail grid home screen with Day / Week / Month / Year filters and bucket / individual selection (`REQ-120`, `REQ-121`, `REQ-122`; `TDS-192`, `TDS-193`, `TDS-194`, `TDS-195`).
- **TASK-M1-009** Implement pinch-to-zoom grid density across configured zoom levels (`REQ-123`; `TDS-196`).

## Goal

Deliver the full Milestone 1 vertical slice: safe Photos permission handling, bucket-level browsing, scope-isolated asset retrieval, early junk classification, manual review controls, denied/limited-access UX, and initial privacy/release guardrails. This milestone must establish the trust and safety baseline that later grouping, ranking, deletion, entitlement, and extension work will build on.

## Task bundle rationale

This milestone is intentionally kept together because the tasks are tightly coupled around the first user-visible workflow: get permission, browse time buckets, fetch only in-scope assets, classify obvious junk, review manually, and preserve privacy guarantees. Splitting these tasks further would risk building UI flows without the permission or scope controls that make them safe.

## Requirement coverage

| Task | Requirement focus |
|---|---|
| TASK-M1-001 | Authorization state machine, deterministic permission transitions, on-device trust surfaces |
| TASK-M1-002 | Time-bucket aggregation and review entry navigation |
| TASK-M1-003 | Scoped fetch behavior and scope isolation verification |
| TASK-M1-004 | Screenshot / large-video junk detection in v1 |
| TASK-M1-005 | Explicit user-controlled review selection and deselection |
| TASK-M1-006 | Denied / limited-library recovery UX |
| TASK-M1-007 | On-device-only privacy and release-readiness enforcement |
| TASK-M1-008 | Photos-style thumbnail grid, Day/Week/Month/Year filters, bucket + individual selection |
| TASK-M1-009 | Pinch-to-zoom grid density from versioned config (presentation-only) |

## Proposed touched areas

- `App/` for app-level state, routing, and primary SwiftUI screens.
- `DedupEngine/` for authorization state, bucket aggregation, asset fetch scope, and junk classification logic.
- `ShareExtension/` should remain untouched in M1 except where interfaces must be prepared non-functionally; no share-flow behavior work in this milestone.
- `Tests/` for unit and integration coverage tied to authorization, bucketing, junk classification, and scope enforcement.
- `config/` only if a static policy or privacy checklist artifact is required for M1; avoid threshold/ranking behavior changes here.
- `fixtures/` if deterministic sample assets or manifest entries are needed for junk classification and scope tests.

## Suggested implementation order

1. **Authorization foundation first**  
   Implement the Photos authorization state machine and permission-derived app states before building any browsing or review surfaces. This gives the UI a safe source of truth for full, limited, denied, and undetermined cases.

2. **Bucket aggregation and scoped fetch next**  
   Build Year / Month bucket aggregation together with bucket-scoped asset retrieval so the browser and data layer evolve together. Add scope-isolation checks at the same time so later review screens cannot accidentally fetch outside the selected bucket.

3. **Junk classification pass**  
   Add screenshot and large-video classification on top of the scoped asset feed so the first review surfaces can display deterministic, explainable junk categories.

4. **Manual review UI**  
   Build the explicit selection / deselection UI only after the authorization, bucket, fetch, and junk surfaces are stable. The review UI should remain manual-first and must not imply automatic deletion or hidden ranking behavior.

5. **Denied / limited recovery UX**  
   Add dedicated UX states and recovery actions for denied and limited-library access, ensuring they connect back to the same authorization state machine rather than introducing separate ad hoc state.

6. **Privacy/release guardrails**  
   Add on-device-only checklist enforcement, privacy checks, and any initial release/readiness assertions after the main flow exists, then verify that these checks cover the implemented code paths.

## Deliverables

- A stable Photos authorization state model wired into app flow decisions.
- Year / Month bucket browser UI backed by deterministic aggregation.
- Bucket-scoped asset fetch behavior with tests proving scope isolation.
- v1 junk classification for screenshots and large videos.
- Manual review surface with explicit selection / deselection controls.
- Denied and limited access UX states with recovery actions.
- Initial on-device/privacy checklist enforcement artifact or code-path validation.
- Apple Photos–style lazy thumbnail grid home screen with Day / Week / Month / Year filters.
- Selection model for select-all-in-bucket and per-asset selection with a visible selected count.
- Pinch-to-zoom grid density sourced from `config/thresholds-v1.json` → `presentation` (presentation-only).

## Tests

### Unit tests

- Authorization state machine transitions: undetermined, authorized, limited, denied, restricted.
- Bucket aggregation logic for Year / Month grouping with stable ordering.
- Bucket-scoped fetch logic to ensure assets outside the requested bucket are excluded.
- Screenshot classification and large-video classification with deterministic fixtures.
- Manual review selection state model, including select/deselect and reset behavior.
- Day / Week / Month / Year bucket aggregation: deterministic grouping, stable newest-first order, empty buckets excluded.
- Selection model: select-all-in-bucket, per-asset toggle, selected-count stability across granularity and zoom changes.
- Pinch-to-zoom density mapping to configured zoom levels; assert density never changes selection or analysis output.

### Integration / UI tests

- End-to-end flow from authorization success into Year / Month browsing.
- Limited-library flow into limited-access UX and recovery action.
- Denied-access flow into denied UX and settings recovery action.
- Review entry from a bucket into scoped asset review.
- Junk category presentation in review without leaking out-of-scope assets.

### Privacy / safety checks

- Assert no network dependency is introduced in the M1 flow.
- Verify no bucket review request can fetch assets outside the active bucket.
- Verify user selection is explicit and reversible in the manual review surface.

## Verification commands

- `./scripts/run_checks.sh`
- Add project-specific `xcodebuild` or Swift test commands inside `scripts/run_checks.sh` as M1 implementation lands.

## Risks

- Authorization handling may fragment if multiple UI surfaces infer permission state independently.
- Bucket aggregation may become inconsistent if date normalization is not centralized.
- Scope isolation can silently regress if later code paths query Photos directly instead of going through the scoped fetch layer.
- Junk classification may become brittle without deterministic fixtures for screenshots and large videos.
- Privacy enforcement may remain superficial if it is only documented and not reflected in tests or code-level assertions.

## Mitigations

- Centralize authorization state in one model/service and route all permission-dependent UI through it.
- Centralize bucketing and scoped fetch in `DedupEngine/` interfaces rather than duplicating date/filter logic in the UI.
- Add fixture-backed tests for screenshots, large videos, and bucket boundaries.
- Treat privacy/on-device guarantees as testable checks, not only checklist prose.

## Non-goals

- Near-duplicate candidate generation, similarity scoring, or group formation (Milestone 2).
- Best-shot ranking or explanation-tag model (Milestone 2).
- Delete-summary bytes accounting (Milestone 2).
- Keep-override at the accept stage and progressive per-cluster result emission (Milestone 2).
- Deletion orchestration, paywall, entitlement, or share extension behavior (Milestone 3).
- Threshold tuning or ranking-signal changes.

## Completion criteria

- All seven M1 tasks are implemented within the selected milestone scope.
- Review agent finds no material issues or only minor notes after the bounded loop.
- Tests exist for authorization, bucketing, scoped fetch, and junk classification.
- Privacy/on-device constraints are reflected in implementation and verification artifacts.
- The orchestrator can advance from `PLAN` to `IMPLEMENT` with no unresolved scope ambiguity.

## Handoff to implementer

Implement exactly the M1 task bundle above. Preserve milestone boundaries, keep all behavior on-device, route all bucket review access through scoped fetch abstractions, and do not begin M2 or M3 work during this pass.
