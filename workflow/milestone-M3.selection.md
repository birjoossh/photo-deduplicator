# Milestone M3 — Selection Document

**Milestone:** M3
**Status:** PLAN
**Date:** 2026-06-21
**Planner:** planner-agent

---

## Selected Tasks

| Task | Description | PRD Requirements | TDS Requirements |
|---|---|---|---|
| TASK-M3-004 | Implement Photos share extension handoff and scoped review flow | REQ-045, REQ-056, REQ-057, REQ-058, REQ-068, REQ-083 | TDS-008, TDS-057, TDS-153, TDS-181, TDS-190 |
| TASK-M3-005 | Add privacy-preserving observability events and dimensions | REQ-028–REQ-040 | TDS-125–TDS-145, TDS-182 |
| TASK-M3-006 | Validate extension/runtime budgets and tune large-library performance | REQ-102 | TDS-107, TDS-108, TDS-112, TDS-164 |
| TASK-M3-007 | Run release-readiness pass against PRD/TDS checklists | REQ-116, REQ-118 | TDS-165–TDS-191 |
| TASK-X-001 | Keep full-traceability-matrix.md updated when requirements change | — | — |
| TASK-X-002 | Treat changes to config/thresholds-v1.json as behavior changes requiring fixture review | TDS-100, TDS-101, TDS-102 | — |
| TASK-X-003 | Expand fixtures/manifest.json with real test assets and expected outputs | TDS-147–TDS-163 | — |
| TASK-X-004 | Add ADRs for threshold changes, ranking-signal changes, or scope changes | — | — |

## Already Completed in M3 (Do Not Re-implement)

- TASK-M3-001: Deletion orchestration with explicit confirmation and success handling (REQ-053, REQ-054, REQ-055, REQ-085, REQ-088, REQ-099, REQ-100).
- TASK-M3-002: Freemium quota tracking and entitlement model (REQ-069, REQ-084, REQ-091, REQ-092, REQ-093).
- TASK-M3-003: Paywall timing at pre-delete summary only (REQ-095, REQ-096, REQ-097).

## M2 Carry-Forward Finding (Medium Severity — Must Fix in M3)

From `workflow/milestone-M2.feedback.md`, Finding 1, carried into M3:

- **File:** `App/Engine/AnalysisEngine.swift:252`
- **Problem:** The `groupType` assignment `featurePrinter != nil ? .nearDuplicate : .nearDuplicate` is a tautology. Both ternary branches resolve to `.nearDuplicate`. The `GroupType.exactDuplicate` case is defined in `App/Models/GroupType.swift` but is never emitted.
- **Fix required:** Pass `PairConfidence` records (already returned by `splitByFeaturePrint` but discarded with `_`) up to `buildDuplicateGroups`. Use the maximum intra-cluster pair closeness to determine `GroupType`: if `closeness >= Thresholds.exactDuplicateMin`, emit `.exactDuplicate`; otherwise emit `.nearDuplicate`.
- **Test required:** Add `GroupTypeClassificationTests.swift` under `Tests/ReclaimTests/` with two cases: one confirming `.exactDuplicate` when the stub FeaturePrinting returns a distance below `1.0 - Thresholds.exactDuplicateMin`, and one confirming `.nearDuplicate` for distances above that floor.
- **Requirement refs:** REQ-041; TDS-037, TDS-069, TDS-070, TDS-071.

## Task Bundle Rationale

These tasks form the completion envelope for the v1 App Store release:

1. **TASK-M3-004** closes the share-extension flow that already has a structural scaffold (`ShareViewController`, `SharedScanFlowView`, `AppGroupBridge`, `AppModel.handleURL`) but lacks a dedicated integration test for scope isolation (TDS-190, Gap F in `spec-verification-report.md`).

2. **TASK-M3-005** closes Gap A from `spec-verification-report.md`: no analytics event layer exists. All 13 required events (TDS-125–TDS-136) and 6 required dimensions (TDS-137–TDS-142) are unimplemented.

3. **TASK-M3-006** closes Gap G: performance budgets were defined as constants in M2 (ADR-M2-002) but were never exercised against real PhotoKit/Vision workloads or against extension-specific memory ceilings. TDS-164 explicitly calls out extension runtime pressure as an edge case.

4. **TASK-M3-007** performs the formal release-readiness checklist pass (TDS-165–TDS-191), which requires the traceability matrix (TASK-X-001), fixture coverage (TASK-X-003), and ADR records (TASK-X-004) to be current.

The cross-cutting tasks (X-001 through X-004) are maintenance obligations that must be discharged in the same M3 iteration as they are gating requirements for the release-readiness pass.
