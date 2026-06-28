# Milestone M6 — Selection

**State:** PLAN
**Date:** 2026-06-23
**Source:** `workflow/state.json` → `current_milestone: M6`, `status: PLAN`

---

## Selected tasks

| Task | Title | Status |
|------|-------|--------|
| TASK-M6-001 | Gate removal preselection and the default kept copy on group similarity/duplicate confidence, not the quality-ranking margin | [ ] open |

## Rationale for selection

TASK-M6-001 is the only task in Milestone 6 and directly addresses the user-reported regression that `REQ-128` ("accept the best copy by default") does not work for near-equal-quality duplicates. The task supersedes the `TDS-210` "already satisfied" claim and corrects the root cause: `buildDuplicateGroups` gates `keepID` and `preCheckedIDs` on the best-shot ranking margin (`ConfidenceBucket.from(margin:)`) instead of on how confidently the group is a duplicate. A group of identical burst shots (margin ≈ 0) triggers `.neutral` → nothing preselected → user is forced to pick manually.

No other open tasks exist in M6. The fix is self-contained within three files. No dependency on future milestones. No blocking on M1–M5 artifacts.

## Requirement traceability

| Requirement | Coverage in this selection |
|-------------|---------------------------|
| REQ-128 | Root cause being fixed — burst/near-equal-quality groups must have a deterministic default keep preselected |
| REQ-050 | Preselection must be confidence-aware (carried through the fix) |
| REQ-086 | Neutral guard for genuinely low-similarity groups must be preserved |

## TDS coverage

TDS-009, TDS-038, TDS-083, TDS-104, TDS-191, TDS-206, TDS-215, TDS-216

## Files in scope

| File | Role |
|------|------|
| `App/Engine/AnalysisEngine.swift` | `buildDuplicateGroups` (lines 377–458) — root of the bug |
| `App/Models/KeepRecommendation.swift` | Add `ConfidenceBucket.from(closeness:)` helper |
| `Tests/ReclaimTests/ConfidencePreselectionTests.swift` | Rewrite two buggy tests; add one new guard test |

## Out of scope

- Deletion flow, paywall timing, permissions, share extension, junk group semantics
- Ranking weights or `Thresholds.swift` values
- `thresholds-v1.json` threshold values
- Any other milestone task
