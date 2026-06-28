# Milestone M5 Review Feedback

## Metadata
- Milestone ID: M5
- Iteration: 2
- Reviewer: review-agent
- Reviewed artifacts:
  - `workflow/milestone-M5.implementation.md` (remediation section)
  - `App/ViewModels/LibraryViewModel.swift`
  - `Tests/ReclaimTests/AsyncLoadingTests.swift`
  - `TASKS.md`
- Outcome: approved

## Summary

All three required fixes from iteration 1 have been correctly applied. `applySnapshot(_:)` is fully removed from `LibraryViewModel.swift` with no remaining call sites. The hydrate-before-fetch temporal ordering comment (TDS-212, TDS-194) is present and accurate in `refresh()`. `AsyncLoadingTests.swift` carries a clear file-level comment documenting the naming deviation from the plan and asserting TDS-213 coverage. The `TASKS.md` checkboxes for TASK-M5-001/002/003 remain `[ ]`, which is correct per the CLAUDE.md workflow policy (the orchestrator flips them on milestone completion, not the implementer). No new material issues were found. All 196 tests continue to pass per the remediation note.

## Findings

### Finding 1 — TASKS.md checkboxes
- Prior severity: low
- Status: RESOLVED (review error — no action required)
- Evidence: `TASKS.md` lines 66–68 correctly show `[ ]` for TASK-M5-001, TASK-M5-002, TASK-M5-003. This is the correct state per CLAUDE.md §Mandatory workflow step 7: "A milestone is complete only when the review agent returns `approved` … and the orchestrator marks the milestone done." The orchestrator is responsible for flipping checkboxes; the implementer must not pre-flip them.

### Finding 2 — File naming (AsyncLoadingTests.swift vs. MainThreadLoadingTests.swift)
- Prior severity: low
- Status: RESOLVED
- Evidence: `Tests/ReclaimTests/AsyncLoadingTests.swift` lines 1–5 contain an explicit block comment stating: the file covers TDS-213, it was named `AsyncLoadingTests.swift` rather than `MainThreadLoadingTests.swift` as the plan listed, and renaming is deferred to avoid `.xcodeproj` risk. The traceability rationale is clear and the tests themselves reference all required IDs (TDS-213, TDS-111, TDS-194, TDS-209, REQ-131) in docstrings and `MARK` sections.

### Finding 3 — applySnapshot dead code
- Prior severity: low
- Status: RESOLVED
- Evidence: `grep -rn "applySnapshot" App/ Tests/` returns no results. `LibraryViewModel.swift` contains no definition or call site for `applySnapshot`. The replacement `applyBuckets(_:assets:)` (line 157) is the sole write path for `@Published` bucket vars and is called on the main actor as required by TDS-213.

### Finding 4 — Hydrate timing comment
- Prior severity: low
- Status: RESOLVED
- Evidence: `LibraryViewModel.swift` lines 79–84 contain the multi-line comment:
  "Hydrate from cache BEFORE starting fetchAssetsIncrementally. This guarantees that buckets appear in the UI immediately on re-launch (TDS-212 temporal ordering: cache hydration precedes incremental reconcile). The sequential flow here (await loadAll → applyBuckets → then fetchAssetsIncrementally) is the structural guarantee for TDS-194's 'fast initial display' contract. Bucketing runs off-MainActor in computeBuckets (TASK-M5-003, TDS-213)."
  The comment accurately describes the code, cites the correct requirement IDs, and satisfies the documentation-only resolution accepted in the iteration 1 decision.

## Positives

All positives noted in iteration 1 remain unchanged and in force. In addition:

- The dead-code removal of `applySnapshot(_:)` eliminates a regression trap: no future contributor can accidentally call it and re-introduce main-thread Bucketing. The Swift strict-concurrency warning surface is also reduced.
- The hydrate comment is precise: it names the exact sequential await chain (`loadAll → applyBuckets → fetchAssetsIncrementally`) and ties each step to the relevant spec reference. This is a higher-quality comment than the minimum required.
- The file-level naming comment in `AsyncLoadingTests.swift` is self-contained — it records the decision, the trade-off (`.xcodeproj` update risk), and the outcome (defer). A future maintainer does not need to dig into git history to understand the discrepancy.

## Residual risks

The residual risks from iteration 1 are unchanged. None are blocking.

- `observeChanges` in `AppModel.handleLibraryChange()` still calls full `refresh()` rather than a lightweight reconcile path (plan Risk 6 / Known Limitation #1). Acknowledged as future optimization.
- `testCancellationHonored` does not verify that `Task.detached` sub-tasks inside `computeBuckets` are also cancelled when the outer task is cancelled. Late spurious `applyBuckets` calls after cancellation are harmless (deferred `isLoading = false` fires first), but the edge case is not covered by test. Acknowledged as future hardening.
- The hydrate-before-fetch temporal ordering is verified by code structure and comment, not by an intermediate-state test. A future regression moving the hydrate after `fetchAssetsIncrementally` would not be caught automatically. Accepted per iteration 1 decision.
- `testFoldAffordanceDistinctFromSelectAll` was not implemented. The separation is structurally enforced in view code. No automated regression guard for future accidental coupling. Acknowledged as future work.

## Decision

- Next action: milestone_done
- All four iteration-1 findings are resolved.
- No new material findings.
- 196 tests pass with 0 failures per the remediation note.
- Safety invariants (deletion flow, paywall, share-extension scope, thresholds, ranking, on-device-only) are entirely untouched.
