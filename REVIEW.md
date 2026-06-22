# REVIEW.md

## Review purpose

Review changes against `prd.md`, `tds.md`, `implementation-plan.md`, `full-traceability-matrix.md`, `TASKS.md`, and the active milestone plan.

## Required output

The review agent must write `workflow/milestone-<id>.feedback.md` using this structure:

- Metadata
- Summary
- Findings
- Positives
- Residual risks
- Decision

## Severity policy

- `high`: correctness, safety, privacy, destructive-flow, scope-isolation, permissions, paywall-timing, threshold, or ranking issues.
- `medium`: missing tests, incomplete requirement coverage, architecture drift, inconsistent state handling.
- `low`: minor maintainability, naming, or polish issues.

## Important review areas

Treat the following as high-scrutiny areas:
- deletion orchestration
- Photos authorization and limited-access handling
- share extension scoping
- threshold-backed grouping or ranking
- privacy / on-device-only guarantees
- paywall placement and entitlement logic

## Review rules

- Prefer merge / approval when issues are not material.
- Every finding must cite file evidence and relevant `REQ-*` / `TDS-*` IDs.
- Do not ask for speculative improvements outside the active milestone scope.
- If feedback can be deferred safely, mark it as future work instead of blocking.
- If no material issues remain, use `approved` or `approved_with_minor_notes`.
