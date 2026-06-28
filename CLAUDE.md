# CLAUDE.md
Use `gh-axi` for GitHub and `chrome-devtools-axi` for browser automation.

## Start here

1. Read `prd.md`, `tds.md`, `implementation-plan.md`, `full-traceability-matrix.md`, and `TASKS.md` before changing code.
2. Treat `TASKS.md` as the source of truth for milestone and task scope.
3. Follow the orchestrated workflow in `workflow/README.md` and `scripts/orchestrate.py`.
4. Work on exactly one orchestrator-selected milestone at a time.
5. Never expand scope beyond the selected tasks unless the review loop explicitly requires it.

## Mandatory workflow

1. The orchestrator selects the next milestone and task bundle.
2. The planner agent writes `workflow/milestone-<id>.selection.md` and `workflow/milestone-<id>.plan.md`.
3. The implementer agent performs the planned work.
4. The review agent writes `workflow/milestone-<id>.feedback.md` using the project review template.
5. The implementer agent may remediate review feedback for at most 3 review iterations per milestone.
6. If the review agent still reports material issues after 3 iterations, escalate to a human instead of continuing.
7. A milestone is complete only when the review agent returns `approved` or `approved_with_minor_notes` and the orchestrator marks the milestone done.

## Safety rules

- Do not modify deletion flow, permissions, paywall timing, share extension scope, threshold config, or ranking logic without preserving the relevant PRD/TDS constraints.
- Do not claim requirements are satisfied without citing the relevant `REQ-*` and `TDS-*` references in plan/review artifacts.
- Do not rewrite `TASKS.md` structure. Only update task status fields in the existing format.
- Do not auto-close escalated milestones.

## Before finishing

- Run the project check scripts referenced by the orchestrator.
- Update milestone artifacts under `workflow/`.
- Ensure the review feedback file exists for the latest iteration.
- Leave clear handoff notes for the next agent or human.
