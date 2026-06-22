# Workflow

This directory stores orchestrator state and milestone handoff artifacts.

## Files

- `state.json`: orchestrator runtime state
- `milestone-<id>.selection.md`: milestone/task selection rationale
- `milestone-<id>.plan.md`: planner output for the active milestone
- `milestone-<id>.feedback.md`: review-agent output using the review template
- `milestone-<id>.done.md`: completion note when milestone closes

## Loop

1. Parse `TASKS.md`.
2. Pick the next eligible milestone with incomplete tasks.
3. Generate selection + plan artifacts.
4. Implement the selected task bundle.
5. Review and write feedback.
6. Remediate and repeat review up to 3 iterations.
7. Close or escalate the milestone.


## Prompt snippets

Use these prompts inside Claude Code to drive one workflow step at a time.

### PLAN state

```text
Read `CLAUDE.md`, `workflow/state.json`, `TASKS.md`, `prd.md`, `tds.md`, `implementation-plan.md`, and `full-traceability-matrix.md`.

Follow the repo workflow exactly.

Use the `planner-agent` to produce the planning artifacts for the active milestone in `workflow/state.json`.

Required outputs:
- update `workflow/milestone-<id>.selection.md` if needed
- write or refine `workflow/milestone-<id>.plan.md`

The plan must include:
- scope
- requirement coverage
- touched files
- implementation order
- tests
- risks
- non-goals
- completion criteria
- implementer handoff

Constraints:
- Use only the currently selected milestone and tasks from `workflow/state.json`.
- Do not edit implementation code.
- Do not begin milestone implementation.
- Stop after the plan is complete and summarize what you wrote.
```

### IMPLEMENT state

```text
Read `CLAUDE.md`, `workflow/state.json`, `TASKS.md`, `workflow/milestone-<id>.plan.md`, `prd.md`, `tds.md`, `implementation-plan.md`, and `full-traceability-matrix.md`.

Follow the repo workflow exactly.

Use the `implementer-agent` to implement the active milestone task bundle.

Requirements:
- implement only the selected tasks in `workflow/state.json`
- preserve milestone boundaries
- run `./scripts/run_checks.sh`
- leave the repo ready for review
- write a short implementation handoff note at `workflow/milestone-<id>.implementation.md`

The handoff note must include:
- files changed
- requirements covered
- checks run
- known limitations
- review focus areas

Constraints:
- Do not start M2 or M3 work.
- Do not modify review artifacts except the implementation handoff note.
- Do not mark the milestone complete.
- Stop after implementation and summarize the changes.
```

### REVIEW state

```text
Read `CLAUDE.md`, `REVIEW.md`, `workflow/state.json`, `TASKS.md`, `workflow/milestone-<id>.plan.md`, `workflow/milestone-<id>.implementation.md`, `prd.md`, `tds.md`, `implementation-plan.md`, and `full-traceability-matrix.md`.

Follow the repo workflow exactly.

Use the `review-agent` to review the active milestone changes and write `workflow/milestone-<id>.feedback.md`.

The feedback file must follow the project review template exactly and include:
- Metadata
- Summary
- Findings
- Positives
- Residual risks
- Decision

Constraints:
- Review only the active milestone scope.
- Every finding must include severity, evidence, requirement refs, required fix, and verification needed.
- Do not request speculative out-of-scope improvements.
- If no material issues remain, use `approved` or `approved_with_minor_notes`.
- Stop after writing the feedback file and summarize the outcome.
```

### REMEDIATE state

```text
Read `CLAUDE.md`, `workflow/state.json`, `workflow/milestone-<id>.plan.md`, `workflow/milestone-<id>.feedback.md`, `prd.md`, `tds.md`, and the current code changes.

Follow the repo workflow exactly.

Use the `implementer-agent` to remediate the active review feedback for the current milestone.

Requirements:
- address only the findings in `workflow/milestone-<id>.feedback.md`
- keep fixes within current milestone scope
- run `./scripts/run_checks.sh`
- update `workflow/milestone-<id>.implementation.md` with what was fixed and what remains

Constraints:
- Do not broaden the milestone scope.
- Do not start another task bundle.
- Do not overwrite the feedback file.
- Stop after remediation and summarize what was fixed.
```

### Single-step orchestrator prompt

```text
Operate as the repo orchestrator for this project.

First read:
- `CLAUDE.md`
- `workflow/state.json`
- `TASKS.md`
- `workflow/README.md`

Then determine the current workflow state and execute exactly one valid next step.

Rules:
- If state is `IDLE` or no active milestone exists, select the next eligible milestone using `./scripts/orchestrate.py select`.
- If state is `PLAN`, use `planner-agent` to produce the plan artifacts only.
- If state is `IMPLEMENT`, use `implementer-agent` to implement the selected milestone only.
- If state is `REVIEW`, use `review-agent` to write the feedback file only.
- If state is `REMEDIATE`, use `implementer-agent` to address current feedback only.
- If state is `ESCALATE`, stop and report escalation.
- If state is `DONE`, stop and report completion, then wait for the next select step.

Always:
- stay within the active milestone scope
- use the repo artifacts as source of truth
- stop after one state transition worth of work
- report the action taken, files updated, and recommended next command
```
