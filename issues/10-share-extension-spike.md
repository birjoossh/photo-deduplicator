# 10 — Share Extension feasibility spike

**Type:** HITL

## What to build

A time-boxed investigation to de-risk the native Photos integration before
committing to it. Build a minimal Action/Share Extension target (sharing the App
Group) that appears when multiple photos are selected in the Photos share sheet,
and determine whether the shared items reliably resolve to **deletable `PHAsset`
local identifiers** — which PhotoKit deletion requires.

The deliverable is a go/no-go decision plus, if needed, a documented fallback
(e.g. match shared images back to library assets by metadata, or rely on the
in-app flow only). This is the top integration risk in the TDS.

## Acceptance criteria

- [ ] A minimal Share Extension appears on multi-select in the Photos share sheet (on a real device)
- [ ] Findings document whether selected items yield resolvable `PHAsset` identifiers, and under what conditions
- [ ] A go/no-go decision on the share-sheet entry point is recorded
- [ ] If "no-go" or "conditional", a fallback approach is documented
- [ ] Outcome is reflected in `tds.md` (§8, §10 risk table)

## Blocked by

- 01 — Walking skeleton: photo access + Year/Month bucket browser
- 08 — Identity & monetization decisions (App Group / bundle identifiers)
